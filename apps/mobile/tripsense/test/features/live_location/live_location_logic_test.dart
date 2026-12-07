import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/live_location/domain/live_location.dart';
import 'package:trip/features/live_location/domain/live_location_logic.dart';

import '../../support/fake_live_location.dart';

Sample at(int seconds, double lat, [double lng = 108.2]) =>
    Sample(t0.add(Duration(seconds: seconds)), lat, lng);

void main() {
  group('distance and time', () {
    test('metres below 1 km, kilometres with one decimal from 1 km', () {
      expect(formatDistance(850.4), '850 m');
      expect(formatDistance(1500), '1.5 km');
      expect(formatDistance(1500, decimalSeparator: ','), '1,5 km');
      expect(formatDistance(-1), '');
      expect(formatDistance(double.nan), '');
    });

    test('whole minutes, at least one, hours from 60 minutes', () {
      expect(formatDuration(10), '1 min');
      expect(formatDuration(204.9), '3 min');
      expect(formatDuration(3600), '1 h');
      expect(formatDuration(3900), '1 h 05');
      expect(formatDuration(204.9, minUnit: 'phút'), '3 phút');
      expect(formatDuration(3900, hourUnit: 'giờ'), '1 giờ 05');
      expect(formatDuration(-5), '');
    });

    test('measures real distances and validates coordinates', () {
      final d = haversineMeters(16, 108, 16.01, 108);
      expect(d, inInclusiveRange(1100, 1125));
      expect(isValidCoordinate(16, 108), isTrue);
      expect(isValidCoordinate(91, 108), isFalse);
      expect(isValidCoordinate(16, double.nan), isFalse);
    });
  });

  group('colours and names', () {
    test('same colour everywhere, different for different members', () {
      final a = assignMemberColors(['c', 'a', 'b']);
      final b = assignMemberColors(['b', 'c', 'a', 'a']);
      expect(a, b);
      expect(a.values.toSet(), hasLength(3));
      expect(a['a'], memberColors[0]);
      expect(a['c'], memberColors[2]);
    });

    test('palette repeats after twelve members and has twelve colours', () {
      final ids = [
        for (var i = 0; i < 13; i++) 'id-${i.toString().padLeft(2, '0')}',
      ];
      final colors = assignMemberColors(ids);
      expect(colors['id-12'], colors['id-00']);
      expect(memberColors.toSet(), hasLength(12));
    });

    test('initial is the first letter in capitals', () {
      expect(initialOf('nhi'), 'N');
      expect(initialOf('  đạt'), 'Đ');
      expect(initialOf(''), '?');
      expect(initialOf(null), '?');
    });

    test('the palette matches the web client, in order', () {
      expect(memberColors.first, 0xFFE8590C);
      expect(memberColors.last, 0xFF5F3DC4);
    });
  });

  group('movement and trend', () {
    test('device speed wins; otherwise it comes from two samples', () {
      expect(
        movementOf(liveMember('a', speed: 1.3), const []).state,
        Movement.moving,
      );
      expect(
        movementOf(liveMember('a', speed: 0.2), const []).state,
        Movement.still,
      );
      expect(
        movementOf(liveMember('a', speed: 0.7), const []).state,
        Movement.moving,
      );

      final moving = movementOf(liveMember('a'), [
        at(0, 16.0),
        at(10, 16.0005),
      ]);
      expect(moving.state, Movement.moving);
      expect(moving.speedMps, greaterThan(0.7));
      expect(
        movementOf(liveMember('a'), [at(0, 16.0), at(10, 16.0)]).state,
        Movement.still,
      );
      expect(movementOf(liveMember('a'), [at(0, 16.0)]).speedMps, isNull);
    });

    test('closer, farther or steady only with samples 10 s apart', () {
      final flag = liveMeetup(lat: 16.0678, lng: 108.2);
      expect(
        trendToFlag([at(0, 16.0), at(5, 16.001)], flag).trend,
        Trend.unknown,
      );
      expect(
        trendToFlag([at(0, 16.0), at(30, 16.001)], flag).trend,
        Trend.closer,
      );
      expect(
        trendToFlag([at(0, 16.001), at(30, 16.0)], flag).trend,
        Trend.farther,
      );
      expect(
        trendToFlag([at(0, 16.0), at(30, 16.00002)], flag).trend,
        Trend.steady,
      );
      expect(
        trendToFlag([at(0, 16.0), at(30, 16.001)], null).trend,
        Trend.unknown,
      );
    });

    test('keeps a rolling 60 s history without duplicating a sample', () {
      var history = recordSamples(const {}, [
        liveMember('a', updatedAt: t0),
      ], t0);
      history = recordSamples(history, [
        liveMember('a', updatedAt: t0.add(const Duration(seconds: 30))),
      ], t0.add(const Duration(seconds: 30)));
      history = recordSamples(history, [
        liveMember('a', updatedAt: t0.add(const Duration(seconds: 30))),
      ], t0.add(const Duration(seconds: 31)));
      expect(history['a'], hasLength(2));
      history = recordSamples(history, [
        liveMember('a', updatedAt: t0.add(const Duration(seconds: 100))),
      ], t0.add(const Duration(seconds: 100)));
      expect(history['a'], hasLength(1));
    });

    test('within 50 m counts as arrived', () {
      final flag = liveMeetup(lat: 16.0678, lng: 108.2247);
      expect(hasArrived(16.0679, 108.2247, flag), isTrue);
      expect(hasArrived(16.07, 108.2247, flag), isFalse);
      expect(hasArrived(16.0679, 108.2247, null), isFalse);
    });
  });

  group('announcing a flag', () {
    final flag = liveMeetup(id: 'm2', by: 'other');

    test('announces a new flag from someone else', () {
      expect(
        shouldAnnounceMeetup(
          meetup: flag,
          lastSeenId: 'm1',
          selfId: 'me',
          isFirstLook: false,
        ),
        isTrue,
      );
      expect(
        shouldAnnounceMeetup(
          meetup: flag,
          lastSeenId: null,
          selfId: 'me',
          isFirstLook: false,
        ),
        isTrue,
      );
    });

    test(
      'stays quiet for the first look, a seen flag, your own flag or none',
      () {
        expect(
          shouldAnnounceMeetup(
            meetup: flag,
            lastSeenId: null,
            selfId: 'me',
            isFirstLook: true,
          ),
          isFalse,
        );
        expect(
          shouldAnnounceMeetup(
            meetup: flag,
            lastSeenId: 'm2',
            selfId: 'me',
            isFirstLook: false,
          ),
          isFalse,
        );
        expect(
          shouldAnnounceMeetup(
            meetup: liveMeetup(id: 'm2', by: 'me'),
            lastSeenId: 'm1',
            selfId: 'me',
            isFirstLook: false,
          ),
          isFalse,
        );
        expect(
          shouldAnnounceMeetup(
            meetup: null,
            lastSeenId: 'm1',
            selfId: 'me',
            isFirstLook: false,
          ),
          isFalse,
        );
      },
    );
  });

  group('member views', () {
    final snapshot = LiveSnapshot(
      serverTime: t0.add(const Duration(seconds: 8)),
      members: [
        liveMember('b'),
        liveMember('a', lat: 16.0678, lng: 108.2247, speed: 1.4, heading: 90),
      ],
      self: SelfSharing(sharing: true, until: t0.add(const Duration(hours: 1))),
      meetup: liveMeetup(by: 'a'),
      travel: LiveTravel(
        mode: TravelMode.moto,
        computedAt: t0,
        members: const [
          TravelMemberInfo(
            userId: 'b',
            distanceM: 4200,
            durationS: 600,
            isRoute: true,
          ),
        ],
      ),
    );
    const identities = [
      MemberIdentity(userId: 'a', displayName: 'Alice'),
      MemberIdentity(userId: 'b', email: 'bob@example.com'),
    ];

    test('yourself first, with names, colours and distances', () {
      final views = buildMemberViews(
        snapshot: snapshot,
        identities: identities,
        selfId: 'b',
        history: const {},
        fallbackName: 'Member',
      );
      expect(views.map((v) => v.userId), ['b', 'a']);
      expect(views[0].name, 'bob');
      expect(views[0].initial, 'B');
      expect(views[0].isSelf, isTrue);
      expect(views[0].distanceM, 4200);
      expect(views[0].durationS, 600);
      expect(views[0].isRoute, isTrue);
      expect(views[1].name, 'Alice');
      expect(views[1].arrived, isTrue);
      expect(views[1].movement, Movement.moving);
      expect(views[0].color, isNot(views[1].color));
      expect(views[0].ageSeconds, 8);
    });

    test('falls back to a straight line, and to a generic name', () {
      final views = buildMemberViews(
        snapshot: liveSnapshot(
          members: snapshot.members,
          meetup: snapshot.meetup,
        ),
        identities: const [],
        selfId: 'x',
        history: const {},
        fallbackName: 'Member',
      );
      final b = views.firstWhere((v) => v.userId == 'b');
      expect(b.name, 'Member B');
      expect(b.isRoute, isFalse);
      expect(b.distanceM, greaterThan(1000));
      expect(b.durationS, isNull);
    });

    test('has no distance without a flag', () {
      final views = buildMemberViews(
        snapshot: liveSnapshot(members: snapshot.members),
        identities: identities,
        selfId: 'a',
        history: const {},
        fallbackName: 'Member',
      );
      expect(
        views.every(
          (v) => v.distanceM == null && v.isRoute == null && !v.arrived,
        ),
        isTrue,
      );
    });
  });
}
