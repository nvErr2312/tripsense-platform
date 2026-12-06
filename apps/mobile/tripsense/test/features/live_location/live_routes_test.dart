import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/live_location/data/live_location_repository_impl.dart';
import 'package:trip/features/live_location/data/position_source.dart';
import 'package:trip/features/live_location/domain/live_location.dart';
import 'package:trip/features/live_location/domain/live_location_logic.dart';
import 'package:trip/features/live_location/presentation/live_location_controller.dart';

import '../../support/fake_live_location.dart';

// A route going south along lng 108.22, from lat 16.07 to 16.06.
const _path = <RoutePoint>[
  (lat: 16.07, lng: 108.22),
  (lat: 16.065, lng: 108.22),
  (lat: 16.06, lng: 108.22),
];

LiveRoute _route(
  String id, {
  bool road = true,
  List<RoutePoint>? path = _path,
  double distance = 1234,
  double duration = 321,
}) => LiveRoute(
  userId: id,
  isRoute: road,
  distanceM: distance,
  durationS: duration,
  computedAt: t0,
  path: road ? path : null,
);

MemberView _view(
  String id, {
  double lat = 16.07,
  double lng = 108.22,
  bool arrived = false,
  int color = 0xFFE8590C,
}) => MemberView(
  userId: id,
  name: id,
  initial: id.toUpperCase(),
  color: color,
  isSelf: false,
  lat: lat,
  lng: lng,
  stale: false,
  ageSeconds: 3,
  movement: Movement.moving,
  trend: Trend.closer,
  arrived: arrived,
);

Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('names', () {
    test('keeps the name a member typed', () {
      expect(chosenName('  Nhicute '), 'Nhicute');
    });

    test('a missing, blank or made-up name counts as no name', () {
      expect(chosenName(null), isNull);
      expect(chosenName('   '), isNull);
      expect(chosenName('TripSense traveler 1A2B3C4D'), isNull);
      expect(chosenName('tripsense traveler 1a2b3c4d'), isNull);
      expect(chosenName('TripSense traveler Minh'), 'TripSense traveler Minh');
    });

    test('others show their profile name, a made-up one falls back', () {
      final snapshot = liveSnapshot(
        members: [liveMember('a'), liveMember('b')],
        sharing: true,
      );
      final views = buildMemberViews(
        snapshot: snapshot,
        identities: const [
          MemberIdentity(userId: 'a', displayName: 'Nhicute'),
          MemberIdentity(
            userId: 'b',
            displayName: 'TripSense traveler 1A2B3C4D',
          ),
        ],
        selfId: 'a',
        history: const {},
        fallbackName: 'Thành viên',
      );
      final byId = {for (final v in views) v.userId: v};
      expect(byId['a']!.name, 'Nhicute');
      expect(byId['a']!.isSelf, isTrue);
      expect(byId['b']!.name, 'Thành viên');
    });
  });

  group('trimPathToPosition', () {
    test('starts the line where the member is now', () {
      final trimmed = trimPathToPosition(_path, 16.0675, 108.22);
      expect(trimmed.first.lat, closeTo(16.0675, 1e-4));
      expect(trimmed.first.lng, closeTo(108.22, 1e-5));
      expect(trimmed.skip(1).map((p) => p.lat), [16.065, 16.06]);
    });

    test('drops the passed middle points', () {
      final trimmed = trimPathToPosition(_path, 16.0625, 108.22);
      expect(trimmed, hasLength(2));
      expect(trimmed.last.lat, 16.06);
    });

    test('stays whole when the member is far from every segment', () {
      expect(trimPathToPosition(_path, 16.065, 108.23), _path);
    });

    test('leaves too-short paths alone', () {
      expect(trimPathToPosition(const [], 16.07, 108.22), isEmpty);
      expect(
        trimPathToPosition(const [(lat: 16.07, lng: 108.22)], 16.07, 108.22),
        hasLength(1),
      );
    });
  });

  group('buildRouteLines', () {
    final flag = liveMeetup(lat: 16.06, lng: 108.22);

    test('a road route is drawn in the member colour', () {
      final lines = buildRouteLines(
        routes: [_route('a')],
        members: [_view('a')],
        meetup: flag,
        selectedUserId: null,
        showAll: true,
      );
      expect(lines, hasLength(1));
      expect(lines.single.color, 0xFFE8590C);
      expect(lines.single.estimate, isFalse);
      expect(lines.single.faded, isFalse);
      expect(lines.single.points.first.lat, closeTo(16.07, 1e-6));
    });

    test('an estimate is a straight line from the member to the flag', () {
      final lines = buildRouteLines(
        routes: [_route('a', road: false)],
        members: [_view('a')],
        meetup: flag,
        selectedUserId: null,
        showAll: true,
      );
      expect(lines.single.estimate, isTrue);
      expect(lines.single.points, hasLength(2));
      expect(lines.single.points.last.lat, 16.06);
    });

    test('nothing without a flag, for arrived or unknown members', () {
      List<RouteLine> build({
        LiveMeetup? meetup,
        List<MemberView>? members,
        String id = 'a',
      }) => buildRouteLines(
        routes: [_route(id)],
        members: members ?? [_view('a')],
        meetup: meetup,
        selectedUserId: null,
        showAll: true,
      );
      expect(build(), isEmpty);
      expect(
        build(meetup: flag, members: [_view('a', arrived: true)]),
        isEmpty,
      );
      expect(build(meetup: flag, id: 'ghost'), isEmpty);
    });

    test('a malformed path falls back to the estimate', () {
      final lines = buildRouteLines(
        routes: [
          _route(
            'a',
            path: const [(lat: 16.07, lng: 999), (lat: 16.06, lng: 108.22)],
          ),
        ],
        members: [_view('a')],
        meetup: flag,
        selectedUserId: null,
        showAll: true,
      );
      expect(lines.single.estimate, isTrue);
    });

    test('the picked member stands out, the others fade, picked is last', () {
      final lines = buildRouteLines(
        routes: [_route('a'), _route('b')],
        members: [_view('a'), _view('b', color: 0xFF1C7ED6)],
        meetup: flag,
        selectedUserId: 'a',
        showAll: true,
      );
      final byId = {for (final l in lines) l.userId: l};
      expect(byId['a']!.selected, isTrue);
      expect(byId['a']!.faded, isFalse);
      expect(byId['b']!.faded, isTrue);
      expect(lines.last.userId, 'a');
    });

    test('with "show all" off only the picked member is drawn', () {
      List<RouteLine> build(String? picked) => buildRouteLines(
        routes: [_route('a'), _route('b')],
        members: [_view('a'), _view('b')],
        meetup: flag,
        selectedUserId: picked,
        showAll: false,
      );
      expect(build(null), isEmpty);
      expect(build('b').map((l) => l.userId), ['b']);
    });

    test('list figures follow the road route being drawn', () {
      final snapshot = liveSnapshot(
        members: [liveMember('a', lat: 16.07, lng: 108.22)],
        meetup: flag,
        travel: LiveTravel(
          mode: TravelMode.moto,
          computedAt: t0,
          members: const [
            TravelMemberInfo(
              userId: 'a',
              distanceM: 5000,
              durationS: 900,
              isRoute: true,
            ),
          ],
        ),
      );
      List<MemberView> views(List<LiveRoute> routes) => buildMemberViews(
        snapshot: snapshot,
        identities: const [],
        selfId: 'x',
        history: const {},
        fallbackName: 'Member',
        routes: routes,
      );
      expect(views([_route('a')]).single.distanceM, 1234);
      expect(views([_route('a')]).single.durationS, 321);
      expect(views([_route('a', road: false)]).single.distanceM, 5000);
      expect(views(const []).single.durationS, 900);
    });
  });

  group('routesFromJson', () {
    test('reads road routes and estimates, skipping what it cannot read', () {
      final routes = routesFromJson({
        'meetupId': 'm1',
        'mode': 'car',
        'routes': [
          {
            'userId': 'a',
            'source': 'ROUTE',
            'distanceM': 1234.5,
            'durationS': 321,
            'computedAt': '2026-12-06T10:00:00Z',
            'path': [
              [108.22, 16.07],
              [108.22, 16.06],
              [999, 16.0],
              'junk',
            ],
          },
          {
            'userId': 'b',
            'source': 'ESTIMATE',
            'distanceM': 800,
            'durationS': 160,
            'computedAt': '2026-12-06T10:00:00Z',
            'path': null,
          },
          {
            'userId': 'c',
            'source': 'ROUTE',
            'distanceM': 10,
            'durationS': 5,
            'computedAt': '2026-12-06T10:00:00Z',
            'path': [
              [108.22, 16.07],
            ],
          },
          {'userId': 'broken'},
          'junk',
        ],
      });
      expect(routes.meetupId, 'm1');
      expect(routes.mode, TravelMode.car);
      expect(routes.routes.map((r) => r.userId), ['a', 'b', 'c']);
      expect(routes.routes[0].isRoute, isTrue);
      expect(routes.routes[0].path, hasLength(2));
      expect(routes.routes[0].path!.first.lat, 16.07);
      expect(routes.routes[1].isRoute, isFalse);
      expect(routes.routes[1].path, isNull);
      // A road route whose path is unusable is only an estimate.
      expect(routes.routes[2].isRoute, isFalse);
    });

    test('copes with an empty answer', () {
      final routes = routesFromJson({'routes': <Object?>[]});
      expect(routes.meetupId, isNull);
      expect(routes.routes, isEmpty);
    });
  });

  group('controller', () {
    late FakeLiveLocationRepository repo;
    late ProviderContainer container;

    LiveLocationState current() =>
        container.read(liveLocationControllerProvider('t1'));

    Future<void> boot(FakeLiveLocationRepository fake) async {
      SharedPreferences.setMockInitialValues({});
      repo = fake;
      container = ProviderContainer(
        overrides: [
          liveLocationRepositoryProvider.overrideWithValue(repo),
          positionSourceProvider.overrideWithValue(FakePositionSource()),
          signedInUserIdProvider.overrideWithValue('u1'),
        ],
      );
      addTearDown(container.dispose);
      container.listen(liveLocationControllerProvider('t1'), (_, _) {});
      await _settle();
    }

    test('asks for routes when there is a flag and keeps them', () async {
      final fake = FakeLiveLocationRepository(
        liveSnapshot(
          members: [liveMember('u2')],
          meetup: liveMeetup(id: 'm1'),
        ),
      )..routesData = LiveRoutes(meetupId: 'm1', routes: [_route('u2')]);
      await boot(fake);
      expect(repo.routesCalls, 1);
      expect(current().routes.single.userId, 'u2');
    });

    test('does not ask without a flag', () async {
      await boot(
        FakeLiveLocationRepository(liveSnapshot(members: [liveMember('u2')])),
      );
      expect(repo.routesCalls, 0);
      expect(current().routes, isEmpty);
    });

    test('routes of an older flag are never kept for a newer one', () async {
      final fake = FakeLiveLocationRepository(
        liveSnapshot(
          members: [liveMember('u2')],
          meetup: liveMeetup(id: 'm2'),
        ),
      )..routesData = LiveRoutes(meetupId: 'm1', routes: [_route('u2')]);
      await boot(fake);
      expect(current().routes, isEmpty);
    });

    test(
      'a failing routes call is silent and leaves the map working',
      () async {
        final fake = FakeLiveLocationRepository(
          liveSnapshot(
            members: [liveMember('u2')],
            meetup: liveMeetup(id: 'm1'),
          ),
        )..routesError = StateError('down');
        await boot(fake);
        expect(current().routes, isEmpty);
        expect(current().error, isNull);
        expect(current().snapshot?.members, hasLength(1));
      },
    );

    test('removing the flag clears the routes', () async {
      final fake = FakeLiveLocationRepository(
        liveSnapshot(
          members: [liveMember('u2')],
          meetup: liveMeetup(id: 'm1'),
        ),
      )..routesData = LiveRoutes(meetupId: 'm1', routes: [_route('u2')]);
      await boot(fake);
      expect(current().routes, isNotEmpty);

      await container
          .read(liveLocationControllerProvider('t1').notifier)
          .removeFlag();
      await _settle();
      expect(current().routes, isEmpty);
    });
  });
}
