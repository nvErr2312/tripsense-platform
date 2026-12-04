import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/app/routes.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/features/calendar/domain/calendar_model.dart';
import 'package:trip/features/calendar/presentation/calendar_screen.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/features/trips/domain/trips.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_trips_repository.dart';
import '../../support/test_app.dart';

void main() {
  useTallScreen();

  group('calendar model', () {
    test('parseDay accepts real dates only', () {
      expect(parseDay('2026-12-24'), DateTime(2026, 12, 24));
      expect(parseDay('2026-02-31'), isNull);
      expect(parseDay('nope'), isNull);
    });

    test('monthCells starts on Monday and pads to whole weeks', () {
      // December 2026 starts on a Tuesday and has 31 days.
      final cells = monthCells(DateTime(2026, 12));
      expect(cells.length % 7, 0);
      expect(cells.first, isNull);
      expect(cells[1], DateTime(2026, 12, 1));
      expect(cells.whereType<DateTime>().length, 31);
    });

    test('trips cover their first and last day, not the days around', () {
      expect(tripCoversDay(sampleTrip, DateTime(2026, 12, 24)), isTrue);
      expect(tripCoversDay(sampleTrip, DateTime(2026, 12, 26)), isTrue);
      expect(tripCoversDay(sampleTrip, DateTime(2026, 12, 23)), isFalse);
      expect(tripCoversDay(sampleTrip, DateTime(2026, 12, 27)), isFalse);
    });

    test('busyDaysOfMonth lists the covered days of that month only', () {
      expect(busyDaysOfMonth([sampleTrip], DateTime(2026, 12)), {24, 25, 26});
      expect(busyDaysOfMonth([sampleTrip], DateTime(2026, 11)), isEmpty);
    });

    test('itemsOnDay picks the items of the matching day', () {
      const itinerary = Itinerary(
        tripId: 't1',
        days: [
          ItineraryDay(
            id: 'd1',
            date: '2026-12-24',
            dayNumber: 1,
            items: [sampleItem],
          ),
          ItineraryDay(id: 'd2', date: '2026-12-25', dayNumber: 2, items: []),
        ],
      );
      expect(itemsOnDay(itinerary, DateTime(2026, 12, 24)), [sampleItem]);
      expect(itemsOnDay(itinerary, DateTime(2026, 12, 25)), isEmpty);
    });
  });

  group('calendar screen', () {
    Future<GoRouter> pump(WidgetTester tester, FakeTripsRepository repo) async {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const CalendarScreen()),
          GoRoute(
            path: Routes.tripPattern,
            builder: (_, state) =>
                Scaffold(body: Text('TRIP ${state.pathParameters['id']}')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripsRepositoryProvider.overrideWithValue(repo),
            signedInUserIdProvider.overrideWithValue('u1'),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildTripSenseTheme(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    Future<void> goToDecember(WidgetTester tester) async {
      final now = DateTime.now();
      final months = (2026 - now.year) * 12 + (12 - now.month);
      for (var i = 0; i < months; i++) {
        await tester.tap(find.byKey(const Key('calendar-next')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('marks trip days and shows the trip and plans of a day', (
      tester,
    ) async {
      await pump(tester, FakeTripsRepository());
      await goToDecember(tester);

      expect(find.byKey(const Key('calendar-dot-2026-12-24')), findsOneWidget);
      expect(find.byKey(const Key('calendar-dot-2026-12-27')), findsNothing);

      await tester.tap(find.byKey(const Key('calendar-day-2026-12-24')));
      await tester.pumpAndSettle();

      expect(find.text('Da Nang escape'), findsWidgets);
      expect(find.text('My Khe beach'), findsOneWidget);
      expect(find.text('08:30'), findsOneWidget);
    });

    testWidgets('a day without trips shows the empty message', (tester) async {
      await pump(tester, FakeTripsRepository());
      await goToDecember(tester);
      await tester.tap(find.byKey(const Key('calendar-day-2026-12-10')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('calendar-empty')), findsOneWidget);
    });

    testWidgets('tapping a trip opens it', (tester) async {
      await pump(tester, FakeTripsRepository());
      await goToDecember(tester);
      await tester.tap(find.byKey(const Key('calendar-day-2026-12-25')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-trip-t1')));
      await tester.pumpAndSettle();
      expect(find.text('TRIP t1'), findsOneWidget);
    });

    testWidgets('shows a retryable error when trips fail to load', (
      tester,
    ) async {
      final repo = FakeTripsRepository()
        ..error = const AppFailure(type: AppFailureType.server);
      await pump(tester, repo);
      expect(find.text('Try again'), findsOneWidget);
      repo.error = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('calendar-month')), findsOneWidget);
    });
  });
}
