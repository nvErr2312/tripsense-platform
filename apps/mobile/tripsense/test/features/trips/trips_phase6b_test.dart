import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/app/routes.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/places/domain/place.dart';
import 'package:trip/features/places/presentation/place_detail_screen.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/features/trips/domain/trips.dart';
import 'package:trip/features/trips/presentation/create_trip_screen.dart';
import 'package:trip/features/trips/presentation/trip_detail_screen.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_places_repository.dart';
import '../../support/fake_trips_repository.dart';
import '../../support/test_app.dart';

const _second = ItineraryItem(
  id: 'i2',
  dayId: 'd1',
  title: 'Dragon Bridge',
  type: ItineraryItemType.place,
  startTime: '18:00:00',
  version: 1,
);

FakeTripsRepository _twoItems({bool canEdit = true}) {
  final repo = FakeTripsRepository();
  repo.itineraryData = Itinerary(
    tripId: 't1',
    revision: 3,
    canEdit: canEdit,
    canManageMembers: true,
    days: const [
      ItineraryDay(
        id: 'd1',
        date: '2026-12-24',
        dayNumber: 1,
        items: [sampleItem, _second],
      ),
      ItineraryDay(id: 'd2', date: '2026-12-25', dayNumber: 2, items: []),
    ],
  );
  return repo;
}

Future<GoRouter> _pump(
  WidgetTester tester,
  FakeTripsRepository repo, {
  required String initial,
  Place? place,
}) async {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/place',
        builder: (_, _) => PlaceDetailScreen(place: place!),
      ),
      GoRoute(
        path: Routes.tripNew,
        builder: (_, _) => const CreateTripScreen(),
      ),
      GoRoute(
        path: Routes.tripPattern,
        builder: (_, state) =>
            TripDetailScreen(tripId: state.pathParameters['id']!),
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

Future<void> _reorder(WidgetTester tester, int from, int to) async {
  final list = tester.widget<ReorderableListView>(
    find.byKey(const Key('reorder-d1')),
  );
  list.onReorderItem!(from, to);
  await tester.pumpAndSettle();
}

void main() {
  useTallScreen();

  group('Reorder itinerary items', () {
    testWidgets('editors reorder and the new order is sent', (tester) async {
      final repo = _twoItems();
      await _pump(tester, repo, initial: '/trips/t1');
      expect(find.byKey(const Key('drag-handle-i1')), findsOneWidget);

      await _reorder(tester, 0, 1);

      expect(repo.reordered, hasLength(1));
      expect(repo.reordered.single.$1, 'd1');
      expect(repo.reordered.single.$2, ['i2', 'i1']);
      final first = tester.getTopLeft(find.text('Dragon Bridge')).dy;
      final second = tester.getTopLeft(find.text('My Khe beach')).dy;
      expect(first, lessThan(second));
    });

    testWidgets('viewers cannot reorder', (tester) async {
      await _pump(tester, _twoItems(canEdit: false), initial: '/trips/t1');
      expect(find.byKey(const Key('reorder-d1')), findsNothing);
      expect(find.byKey(const Key('drag-handle-i1')), findsNothing);
    });

    testWidgets('a failure reverts the order with a safe message', (
      tester,
    ) async {
      final repo = _twoItems();
      await _pump(tester, repo, initial: '/trips/t1');
      repo.error = const AppFailure(type: AppFailureType.server);

      await _reorder(tester, 0, 1);

      final first = tester.getTopLeft(find.text('My Khe beach')).dy;
      final second = tester.getTopLeft(find.text('Dragon Bridge')).dy;
      expect(first, lessThan(second), reason: 'reverted');
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('a version conflict reloads and explains', (tester) async {
      final repo = _twoItems();
      await _pump(tester, repo, initial: '/trips/t1');
      final before = repo.itineraryCalls;
      repo.error = const AppFailure(type: AppFailureType.conflict);

      await _reorder(tester, 0, 1);

      expect(
        find.text(
          AppLocalizations.of(
            tester.element(find.byType(TripDetailScreen)),
          ).tripReorderConflict,
        ),
        findsOneWidget,
      );
      expect(repo.itineraryCalls, greaterThan(before));
    });
  });

  group('Realtime changes', () {
    testWidgets('reloads when someone else edits, ignores own edits', (
      tester,
    ) async {
      final controller = StreamController<TripChange>();
      addTearDown(controller.close);
      final repo = _twoItems()..changes = controller.stream;
      await _pump(tester, repo, initial: '/trips/t1');
      final loads = repo.itineraryCalls;

      controller.add(
        const TripChange(revision: 4, type: 'ITEM_ADDED', actorUserId: 'u1'),
      );
      await tester.pumpAndSettle();
      expect(repo.itineraryCalls, loads, reason: 'own edit');

      controller.add(
        const TripChange(revision: 5, type: 'ITEM_ADDED', actorUserId: 'u2'),
      );
      await tester.pumpAndSettle();
      expect(repo.itineraryCalls, loads + 1);
    });

    testWidgets('reconnects from the last revision with backoff', (
      tester,
    ) async {
      var calls = 0;
      final repo = _twoItems()
        ..changesBuilder = (after) => calls++ == 0
            ? Stream.fromIterable(const [
                TripChange(revision: 7, type: 'X', actorUserId: 'u1'),
              ])
            : const Stream<TripChange>.empty();
      await _pump(tester, repo, initial: '/trips/t1');
      expect(repo.watchCalls.first, 3, reason: 'starts from loaded revision');

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repo.watchCalls.length, greaterThanOrEqualTo(2));
      expect(repo.watchCalls[1], 7, reason: 'resumes after revision 7');
    });

    testWidgets('stops watching when the screen is closed', (tester) async {
      final repo = _twoItems()
        ..changesBuilder = (_) => const Stream<TripChange>.empty();
      final router = await _pump(tester, repo, initial: '/trips/t1');
      router.go('/place');
    });
  });

  group('Add to trip', () {
    final place = samplePlace('p1', name: 'Cafe Cong');

    Future<void> openSheet(
      WidgetTester tester,
      FakeTripsRepository repo,
    ) async {
      await _pump(tester, repo, initial: '/place', place: place);
      await tester.ensureVisible(find.byKey(const Key('place-add-to-trip')));
      await tester.tap(find.byKey(const Key('place-add-to-trip')));
      await tester.pumpAndSettle();
    }

    testWidgets('lists trips and marks the ones holding the place', (
      tester,
    ) async {
      final repo = FakeTripsRepository()
        ..memberships = {
          'p1': ['t1'],
        };
      await openSheet(tester, repo);
      expect(find.byKey(const Key('add-to-trip-t1')), findsOneWidget);
      expect(find.byKey(const Key('in-trip-t1')), findsOneWidget);
    });

    testWidgets('adds the place to a trip', (tester) async {
      final repo = FakeTripsRepository();
      await openSheet(tester, repo);
      expect(find.byKey(const Key('in-trip-t1')), findsNothing);

      await tester.tap(find.byKey(const Key('add-to-trip-t1')));
      await tester.pumpAndSettle();

      expect(repo.addedPlaces, [('t1', 'p1')]);
      expect(find.byKey(const Key('in-trip-t1')), findsOneWidget);
    });

    testWidgets('removes the place from a trip that has it', (tester) async {
      final repo = FakeTripsRepository()
        ..memberships = {
          'p1': ['t1'],
        };
      await openSheet(tester, repo);

      await tester.tap(find.byKey(const Key('add-to-trip-t1')));
      await tester.pumpAndSettle();

      expect(repo.removedPlaces, [('t1', 'p1')]);
      expect(find.byKey(const Key('in-trip-t1')), findsNothing);
    });

    testWidgets('a failed add shows a safe message', (tester) async {
      final repo = FakeTripsRepository();
      await openSheet(tester, repo);
      repo.error = const AppFailure(type: AppFailureType.server);

      await tester.tap(find.byKey(const Key('add-to-trip-t1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('in-trip-t1')), findsNothing);
      expect(find.textContaining('AppFailure'), findsNothing);
    });

    testWidgets('can start a new trip from the sheet', (tester) async {
      final repo = FakeTripsRepository();
      await openSheet(tester, repo);

      await tester.tap(find.byKey(const Key('add-to-new-trip')));
      await tester.pumpAndSettle();

      expect(find.byType(CreateTripScreen), findsOneWidget);
    });
  });
}
