import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/live_location/data/live_location_repository_impl.dart';
import 'package:trip/features/live_location/data/position_source.dart';
import 'package:trip/features/live_location/domain/glide.dart';
import 'package:trip/features/live_location/domain/live_location.dart';
import 'package:trip/features/live_location/domain/live_location_logic.dart';
import 'package:trip/features/live_location/presentation/live_location_controller.dart';

import '../../support/fake_live_location.dart';

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

LiveRoute _route(String id) => LiveRoute(
  userId: id,
  isRoute: true,
  distanceM: 2000,
  durationS: 300,
  computedAt: t0,
  path: const [(lat: 16.05, lng: 108.20), (lat: 16.05, lng: 108.23)],
);

List<MemberView> _views(
  List<LiveMember> members, {
  History history = const {},
  PositionReport? self,
}) => buildMemberViews(
  snapshot: liveSnapshot(members: members),
  identities: const [],
  selfId: 'u1',
  history: history,
  fallbackName: 'Member',
  selfPosition: self,
);

void main() {
  test('your own dot follows this device, not the server echo', () {
    final view = _views(
      [liveMember('u1', lat: 16.05, lng: 108.20)],
      self: const PositionReport(
        lat: 16.051,
        lng: 108.201,
        speedMps: 4,
        headingDeg: 90,
      ),
    ).single;
    expect(view.lat, 16.051);
    expect(view.headingDeg, 90);
    expect(view.movement, Movement.moving);
  });

  test('without a device heading the last step gives it, and it is kept', () {
    var history = recordSamples(const {}, [
      liveMember('u2', lat: 16.05, lng: 108.20, updatedAt: t0),
    ], t0);
    LiveMember at(int seconds, double lng) => liveMember(
      'u2',
      lat: 16.05,
      lng: lng,
      updatedAt: t0.add(Duration(seconds: seconds)),
    );
    history = recordSamples(history, [at(2, 108.2001)], t0);
    expect(history['u2']!.last.headingDeg, closeTo(90, 0.5));
    // Standing still afterwards keeps pointing the same way.
    history = recordSamples(history, [at(4, 108.2001)], t0);
    expect(
      _views([at(4, 108.2001)], history: history).single.headingDeg,
      closeTo(90, 0.5),
    );
  });

  test('lines to the same flag run side by side', () {
    final lines = buildRouteLines(
      routes: [_route('b'), _route('a')],
      members: _views([
        liveMember('a', lat: 16.05, lng: 108.20),
        liveMember('b', lat: 16.05, lng: 108.20),
      ]),
      meetup: liveMeetup(),
      selectedUserId: null,
      showAll: true,
    );
    final offsets = {for (final l in lines) l.userId: l.offset};
    expect(offsets, {'a': -3, 'b': 3});
  });

  test('a marker slides to its new place, and jumps when it is far', () {
    final glide = Glide((lat: 16.0, lng: 108.0));
    final start = DateTime(2026);
    const second = Duration(seconds: 1);
    glide.moveTo((lat: 16.001, lng: 108.0), start, second);
    expect(
      glide.at(start.add(const Duration(milliseconds: 500))).lat,
      closeTo(16.0005, 1e-9),
    );
    expect(glide.at(start.add(second)).lat, 16.001);
    glide.moveTo((lat: 16.1, lng: 108.0), start.add(second), second);
    expect(glide.at(start.add(second)).lat, 16.1);
  });

  test('leaving your route twice in a row asks for a new one', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FakeLiveLocationRepository(liveSnapshot(meetup: liveMeetup()))
      ..routesData = LiveRoutes(meetupId: 'm1', routes: [_route('u1')]);
    final positions = FakePositionSource();
    final container = ProviderContainer(
      overrides: [
        liveLocationRepositoryProvider.overrideWithValue(repo),
        positionSourceProvider.overrideWithValue(positions),
        signedInUserIdProvider.overrideWithValue('u1'),
      ],
    );
    addTearDown(container.dispose);
    container.listen(liveLocationControllerProvider('t1'), (_, _) {});
    await _settle();
    final controller = container.read(
      liveLocationControllerProvider('t1').notifier,
    );
    await controller.startSharing(60);
    await _settle();
    final before = repo.routesCalls;

    await positions.emit(16.0501, 108.21); // on the road
    await positions.emit(16.052, 108.211); // 220 m off, once
    await _settle();
    expect(repo.routesCalls, before);

    await positions.emit(16.052, 108.212);
    await _settle();
    expect(repo.routesCalls, before + 1);
  });
}
