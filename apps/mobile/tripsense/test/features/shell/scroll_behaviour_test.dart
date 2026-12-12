import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/app/routes.dart';
import 'package:trip/features/chat/presentation/chat_controller.dart';
import 'package:trip/features/collections/data/collections_repository_impl.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/places/data/places_repository_impl.dart';
import 'package:trip/features/places/domain/place.dart';
import 'package:trip/features/places/presentation/explore_screen.dart';
import 'package:trip/features/places/presentation/place_detail_screen.dart';
import 'package:trip/features/shell/main_shell.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/features/trips/domain/trips.dart';
import 'package:trip/features/trips/presentation/trip_detail_screen.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_collections_repository.dart';
import '../../support/fake_places_repository.dart';
import '../../support/fake_trips_repository.dart';

Widget _host(GoRouter router, {Place? details}) => ProviderScope(
  overrides: [
    placesRepositoryProvider.overrideWithValue(
      FakePlacesRepository()
        ..detailsResult = details
        ..feedResult = [
          for (var i = 0; i < 8; i++) samplePlace('$i', name: 'Place $i'),
        ],
    ),
    collectionsRepositoryProvider.overrideWithValue(
      FakeCollectionsRepository(),
    ),
    tripsRepositoryProvider.overrideWithValue(
      FakeTripsRepository()
        ..itineraryData = Itinerary(
          tripId: 't1',
          revision: 3,
          canEdit: true,
          canManageMembers: true,
          days: [
            for (var d = 1; d <= 2; d++)
              ItineraryDay(
                id: 'd$d',
                date: '2026-12-2$d',
                dayNumber: d,
                items: [
                  for (var i = 0; i < 8; i++)
                    ItineraryItem(
                      id: 'd$d-$i',
                      dayId: 'd$d',
                      title: 'Stop $d-$i',
                      type: ItineraryItemType.place,
                    ),
                ],
              ),
          ],
        ),
    ),
    signedInUserIdProvider.overrideWithValue('u1'),
    chatUnreadProvider.overrideWithValue(const AsyncLoading()),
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
);

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('Explore swaps the band for a compact bar when scrolled', (
    tester,
  ) async {
    await _phone(tester);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: ExploreScreen()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_host(router));
    await tester.pumpAndSettle();
    const bar = Key('explore-compact-bar');
    expect(find.byKey(bar), findsNothing);

    await tester.drag(
      find.byKey(const Key('explore-list')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(bar), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('explore-list')),
      const Offset(0, 900),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(bar), findsNothing);
  });

  testWidgets(
    'the tab bar folds away on scroll down and returns on scroll up',
    (tester) async {
      await _phone(tester);
      Widget page(String name) => ListView(
        key: Key('list-$name'),
        children: [
          for (var i = 0; i < 40; i++) ListTile(title: Text('$name $i')),
        ],
      );
      final router = GoRouter(
        initialLocation: Routes.trips,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MainShell(navigationShell: shell),
            branches: [
              for (final path in [Routes.explore, Routes.trips])
                StatefulShellBranch(
                  routes: [GoRoute(path: path, builder: (_, _) => page(path))],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(_host(router));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tab-bar'));
      final list = find.byKey(const Key('list-${Routes.trips}'));
      final shown = tester.getTopLeft(bar).dy;

      await tester.drag(list, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bar).dy, greaterThan(shown));

      await tester.drag(list, const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bar).dy, shown);
    },
  );

  testWidgets('a stay shows light status icons until its header collapses', (
    tester,
  ) async {
    await _phone(tester);
    // Short enough that the page has something to scroll.
    tester.view.physicalSize = const Size(400, 500);
    final stay = Place(
      id: 's',
      name: 'Sea hotel',
      categories: const ['hotel'],
      description: List.filled(60, 'A quiet room by the sea.').join(' '),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => PlaceDetailScreen(place: stay),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_host(router, details: stay));
    await tester.pumpAndSettle();
    SystemUiOverlayStyle? style() => tester
        .widget<SliverAppBar>(find.byType(SliverAppBar))
        .systemOverlayStyle;
    // No photo, so no tall header: the status icons follow the page.
    expect(style(), SystemUiOverlayStyle.dark);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(style(), SystemUiOverlayStyle.dark);
  });

  testWidgets('the day header stays pinned while its stops scroll', (
    tester,
  ) async {
    await _phone(tester);
    final router = GoRouter(
      initialLocation: Routes.tripPattern.replaceFirst(':id', 't1'),
      routes: [
        GoRoute(
          path: Routes.tripPattern,
          builder: (_, state) =>
              TripDetailScreen(tripId: state.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_host(router));
    await tester.pumpAndSettle();
    final list = find.byKey(const Key('itinerary-list'));
    await tester.scrollUntilVisible(
      find.text('Stop 1-6'),
      200,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();

    final header = find.byKey(const Key('day-header-d1'));
    expect(header, findsOneWidget);
    expect(
      tester.getTopLeft(header).dy,
      tester.getBottomLeft(find.byType(AppBar)).dy,
    );
    expect(tester.takeException(), isNull);
  });
}
