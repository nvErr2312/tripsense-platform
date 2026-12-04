import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../collections/presentation/collections_controller.dart';
import '../data/trips_repository_impl.dart';
import '../domain/trips.dart';
import '../domain/trips_repository.dart';

TripsRepository _repo(Ref ref) => ref.read(tripsRepositoryProvider);

/// Paged list of the user's trips (infinite scroll, 20 per page).
class TripsController extends AsyncNotifier<TripPage> {
  bool _loadingMore = false;

  @override
  Future<TripPage> build() {
    if (ref.watch(signedInUserIdProvider) == null) {
      return Future.value(const TripPage(items: [], page: 0, totalPages: 0));
    }
    return _repo(ref).list();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repo(ref).list);
  }

  /// Appends the next page; failures keep the current list.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || _loadingMore) return;
    _loadingMore = true;
    try {
      final next = await _repo(ref).list(page: current.page + 1);
      state = AsyncData(
        TripPage(
          items: [...current.items, ...next.items],
          page: next.page,
          totalPages: next.totalPages,
        ),
      );
    } on Object {
      // Keep what we have; the user can scroll again to retry.
    } finally {
      _loadingMore = false;
    }
  }

  /// Creates a trip and puts it first in the list. Throws `AppFailure`.
  Future<Trip> create(NewTrip trip) async {
    final created = await _repo(ref).create(trip);
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        TripPage(
          items: [created, ...current.items],
          page: current.page,
          totalPages: current.totalPages,
        ),
      );
    }
    return created;
  }

  void remove(String tripId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      TripPage(
        items: [
          for (final t in current.items)
            if (t.id != tripId) t,
        ],
        page: current.page,
        totalPages: current.totalPages,
      ),
    );
  }
}

final tripsControllerProvider =
    AsyncNotifierProvider<TripsController, TripPage>(
      TripsController.new,
      retry: (_, _) => null,
    );

/// Invitations waiting for the signed-in user.
final pendingInvitationsProvider =
    AsyncNotifierProvider<PendingInvitationsController, List<TripInvitation>>(
      PendingInvitationsController.new,
      retry: (_, _) => null,
    );

class PendingInvitationsController extends AsyncNotifier<List<TripInvitation>> {
  @override
  Future<List<TripInvitation>> build() {
    if (ref.watch(signedInUserIdProvider) == null) {
      return Future.value(const []);
    }
    return _repo(ref).pendingInvitations();
  }

  /// Accepts or declines, then refreshes the trips list on accept.
  Future<void> respond(
    TripInvitation invitation, {
    required bool accept,
  }) async {
    await _repo(ref).respondInvitation(invitation.id, accept: accept);
    state = AsyncData([
      for (final i in state.value ?? const <TripInvitation>[])
        if (i.id != invitation.id) i,
    ]);
    if (accept) ref.invalidate(tripsControllerProvider);
  }
}

/// One trip, loaded by id (list rows are only a cache for the first paint).
final tripProvider = FutureProvider.autoDispose.family<Trip, String>((
  ref,
  tripId,
) {
  ref.watch(signedInUserIdProvider);
  return _repo(ref).get(tripId);
}, retry: (_, _) => null);

/// Itinerary with mutations that keep the revision in sync.
class ItineraryController extends AsyncNotifier<Itinerary> {
  ItineraryController(this.tripId);

  final String tripId;

  StreamSubscription<TripChange>? _subscription;
  Timer? _retryTimer;
  int _lastRevision = 0;
  Duration _backoff = _minBackoff;
  bool _stopped = false;

  static const _minBackoff = Duration(seconds: 1);
  static const _maxBackoff = Duration(seconds: 30);

  @override
  Future<Itinerary> build() async {
    ref.watch(signedInUserIdProvider);
    _stopped = false;
    ref.onDispose(_stopWatching);
    final itinerary = await _repo(ref).itinerary(tripId);
    _lastRevision = itinerary.revision;
    _watch();
    return itinerary;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _repo(ref).itinerary(tripId));
    final revision = state.value?.revision;
    if (revision != null && revision > _lastRevision) _lastRevision = revision;
  }

  /// Live updates (SSE). The stream ends whenever the server closes it, so
  /// reconnect from the last seen revision with exponential backoff.
  void _watch() {
    if (_stopped || !ref.mounted) return;
    _subscription?.cancel();
    _subscription = _repo(ref)
        .watchChanges(tripId, afterRevision: _lastRevision)
        .listen(
          _onChange,
          onError: (Object _) => _scheduleReconnect(),
          onDone: _scheduleReconnect,
          cancelOnError: true,
        );
  }

  void _onChange(TripChange change) {
    _backoff = _minBackoff;
    if (change.revision > _lastRevision) _lastRevision = change.revision;
    final me = ref.read(signedInUserIdProvider);
    // Our own edits already refreshed the screen.
    if (change.actorUserId != null && change.actorUserId == me) return;
    _reload();
  }

  void _scheduleReconnect() {
    if (_stopped || !ref.mounted) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(_backoff, _watch);
    final doubled = _backoff * 2;
    _backoff = doubled > _maxBackoff ? _maxBackoff : doubled;
  }

  void _stopWatching() {
    _stopped = true;
    _retryTimer?.cancel();
    _subscription?.cancel();
  }

  /// Re-reads silently so edits made elsewhere (and revisions) stay current.
  Future<void> _reload() async {
    final next = await AsyncValue.guard(() => _repo(ref).itinerary(tripId));
    if (!ref.mounted) return;
    // A failed silent refresh keeps what is on screen.
    if (next.hasError && state.hasValue) return;
    state = next;
    final revision = next.value?.revision;
    if (revision != null && revision > _lastRevision) _lastRevision = revision;
  }

  /// Moves items inside [day]. Shows the new order at once; on failure the
  /// old order comes back and the error is rethrown. A version conflict
  /// (someone else edited the day) reloads the latest itinerary first.
  Future<void> reorder(ItineraryDay day, List<String> orderedIds) async {
    final current = state.value;
    if (current == null) return;
    final byId = {for (final item in day.items) item.id: item};
    final reordered = ItineraryDay(
      id: day.id,
      date: day.date,
      dayNumber: day.dayNumber,
      version: day.version,
      items: [for (final id in orderedIds) byId[id]!],
    );
    state = AsyncData(_withDay(current, reordered));
    try {
      final saved = await _repo(ref).reorderItems(
        tripId,
        day,
        orderedIds,
        expectedTripRevision: current.revision,
      );
      if (!ref.mounted) return;
      final latest = state.value ?? current;
      state = AsyncData(_withDay(latest, saved));
      await _reload();
    } on Object catch (e) {
      if (!ref.mounted) rethrow;
      if (e is AppFailure && e.type == AppFailureType.conflict) {
        await _reload();
      } else {
        final latest = state.value ?? current;
        state = AsyncData(_withDay(latest, day));
      }
      rethrow;
    }
  }

  Itinerary _withDay(Itinerary source, ItineraryDay replacement) => Itinerary(
    tripId: source.tripId,
    revision: source.revision,
    canEdit: source.canEdit,
    canManageMembers: source.canManageMembers,
    days: [
      for (final d in source.days) d.id == replacement.id ? replacement : d,
    ],
  );

  Future<void> addItem(String dayId, NewItineraryItem item) async {
    final revision = state.value?.revision;
    await _repo(
      ref,
    ).addItem(tripId, dayId, item, expectedTripRevision: revision);
    await _reload();
  }

  Future<void> setStatus(ItineraryItem item, ItineraryItemStatus status) async {
    await _repo(ref).setItemStatus(tripId, item, status);
    await _reload();
  }

  Future<void> updateItem(ItineraryItem item, NewItineraryItem changes) async {
    await _repo(ref).updateItem(tripId, item, changes);
    await _reload();
  }

  Future<void> deleteItem(ItineraryItem item) async {
    await _repo(ref).deleteItem(tripId, item, revision: state.value?.revision);
    await _reload();
  }
}

final itineraryControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ItineraryController, Itinerary, String>(
      ItineraryController.new,
      retry: (_, _) => null,
    );

/// Members + pending invitations of a trip.
class CollaborationController extends AsyncNotifier<TripCollaboration> {
  CollaborationController(this.tripId);

  final String tripId;

  @override
  Future<TripCollaboration> build() {
    ref.watch(signedInUserIdProvider);
    return _repo(ref).collaboration(tripId);
  }

  Future<void> _reload() async {
    state = await AsyncValue.guard(() => _repo(ref).collaboration(tripId));
  }

  Future<void> invite(
    String email,
    TripMemberRole role, {
    String? message,
  }) async {
    await _repo(ref).invite(tripId, email: email, role: role, message: message);
    await _reload();
  }

  Future<void> changeRole(TripMember member, TripMemberRole role) async {
    await _repo(ref).changeRole(tripId, member.id, role);
    await _reload();
  }

  Future<void> remove(TripMember member) async {
    await _repo(ref).removeMember(tripId, member.id);
    await _reload();
  }
}

final collaborationControllerProvider = AsyncNotifierProvider.autoDispose
    .family<CollaborationController, TripCollaboration, String>(
      CollaborationController.new,
      retry: (_, _) => null,
    );
