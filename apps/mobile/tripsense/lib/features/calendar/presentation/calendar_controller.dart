import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../collections/presentation/collections_controller.dart';
import '../../trips/data/trips_repository_impl.dart';
import '../../trips/domain/trips.dart';
import '../domain/calendar_model.dart';

/// Every trip of the user (calendar needs all of them, not one page).
/// Capped at 10 pages of 20 to bound the work.
class CalendarTripsController extends AsyncNotifier<List<Trip>> {
  @override
  Future<List<Trip>> build() async {
    if (ref.watch(signedInUserIdProvider) == null) return const [];
    return _loadAll();
  }

  Future<List<Trip>> _loadAll() async {
    final repo = ref.read(tripsRepositoryProvider);
    final all = <Trip>[];
    var page = 0;
    while (page < 10) {
      final result = await repo.list(page: page);
      all.addAll(result.items);
      if (!result.hasMore) break;
      page++;
    }
    return all;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_loadAll);
  }
}

final calendarTripsProvider =
    AsyncNotifierProvider<CalendarTripsController, List<Trip>>(
      CalendarTripsController.new,
    );

class _MonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  /// Moves the visible month and keeps the agenda on a day of that month
  /// (today when it is the current month, otherwise the 1st).
  void shift(int months) {
    state = DateTime(state.year, state.month + months);
    final now = DateTime.now();
    final sameMonth = state.year == now.year && state.month == now.month;
    ref
        .read(calendarSelectedDayProvider.notifier)
        .select(sameMonth ? now : state);
  }

  void today() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month);
  }
}

final calendarMonthProvider = NotifierProvider<_MonthNotifier, DateTime>(
  _MonthNotifier.new,
);

class _SelectedDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => dateOnly(DateTime.now());

  void select(DateTime day) => state = dateOnly(day);
}

final calendarSelectedDayProvider =
    NotifierProvider<_SelectedDayNotifier, DateTime>(_SelectedDayNotifier.new);

/// Itinerary entries of the trips that cover the selected day.
final calendarEntriesProvider = FutureProvider.autoDispose<List<CalendarEntry>>(
  (ref) async {
    final trips = await ref.watch(calendarTripsProvider.future);
    final day = ref.watch(calendarSelectedDayProvider);
    final repo = ref.read(tripsRepositoryProvider);
    final entries = <CalendarEntry>[];
    for (final trip in tripsOnDay(trips, day)) {
      try {
        final itinerary = await repo.itinerary(trip.id);
        entries.addAll([
          for (final item in itemsOnDay(itinerary, day))
            CalendarEntry(trip: trip, item: item),
        ]);
      } on Object {
        // One unreadable trip must not hide the others.
      }
    }
    entries.sort(
      (a, b) =>
          (a.item.startTime ?? '99:99').compareTo(b.item.startTime ?? '99:99'),
    );
    return entries;
  },
);
