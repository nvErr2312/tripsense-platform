/// Pure rules of group live location: colours, movement, trend, arrival and the
/// once-per-device flag announcement. Mirrors the web module so both clients agree.
library;

import 'dart:math' as math;

import 'live_location.dart';

/// One colour per member, the same on every device: members are ordered by user
/// id and take the palette in turn. The web uses the same list in the same order.
const memberColors = <int>[
  0xFFE8590C,
  0xFF1C7ED6,
  0xFF2F9E44,
  0xFFAE3EC9,
  0xFFF08C00,
  0xFF0CA678,
  0xFFD6336C,
  0xFF4263EB,
  0xFF9C5B21,
  0xFF1098AD,
  0xFFC92A2A,
  0xFF5F3DC4,
];

Map<String, int> assignMemberColors(Iterable<String> userIds) {
  final sorted = userIds.toSet().toList()..sort();
  return {
    for (var i = 0; i < sorted.length; i++)
      sorted[i]: memberColors[i % memberColors.length],
  };
}

/// First letter of [name], upper-cased; "?" when there is none.
String initialOf(String? name) {
  final trimmed = (name ?? '').trim();
  if (trimmed.isEmpty) return '?';
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 6371000 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

bool isValidCoordinate(double lat, double lng) =>
    lat.isFinite && lng.isFinite && lat.abs() <= 90 && lng.abs() <= 180;

/// Metres below 1 km ("850 m"), kilometres with one decimal from 1 km ("1.5 km").
String formatDistance(double meters, {String decimalSeparator = '.'}) {
  if (!meters.isFinite || meters < 0) return '';
  if (meters < 1000) return '${meters.round()} m';
  final km = (meters / 1000)
      .toStringAsFixed(1)
      .replaceAll('.', decimalSeparator);
  return '$km km';
}

/// Whole minutes, at least 1 ("3 min"); "1 h 05" style from 60 minutes.
String formatDuration(
  double seconds, {
  String minUnit = 'min',
  String hourUnit = 'h',
}) {
  if (!seconds.isFinite || seconds < 0) return '';
  final minutes = math.max(1, (seconds / 60).round());
  if (minutes < 60) return '$minutes $minUnit';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0
      ? '$hours $hourUnit'
      : '$hours $hourUnit ${rest.toString().padLeft(2, '0')}';
}

/// At or above this a member counts as moving rather than standing still.
const movingSpeedMps = 0.7;
const _historyWindow = Duration(seconds: 60);
const _trendMinGap = Duration(seconds: 10);
const _trendSteadyMeters = 10.0;

class Sample {
  const Sample(this.at, this.lat, this.lng);

  final DateTime at;
  final double lat;
  final double lng;
}

typedef History = Map<String, List<Sample>>;

/// Adds the latest positions to [history] and forgets samples past the window.
History recordSamples(
  History history,
  Iterable<LiveMember> members,
  DateTime now,
) {
  final next = <String, List<Sample>>{};
  for (final member in members) {
    final samples = [...?history[member.userId]];
    if (samples.isEmpty || samples.last.at != member.updatedAt) {
      samples.add(Sample(member.updatedAt, member.lat, member.lng));
    }
    next[member.userId] = [
      for (final s in samples)
        if (now.difference(s.at) <= _historyWindow) s,
    ];
  }
  return next;
}

enum Movement { moving, still }

class MovementInfo {
  const MovementInfo(this.state, this.speedMps);

  final Movement state;
  final double? speedMps;
}

/// The device's own speed wins; without it, speed comes from the two latest samples.
MovementInfo movementOf(LiveMember member, List<Sample> samples) {
  final reported = member.speedMps;
  if (reported != null) {
    return MovementInfo(
      reported >= movingSpeedMps ? Movement.moving : Movement.still,
      reported,
    );
  }
  if (samples.length >= 2) {
    final a = samples[samples.length - 2];
    final b = samples[samples.length - 1];
    final seconds = b.at.difference(a.at).inMilliseconds / 1000;
    if (seconds >= 1) {
      final speed = haversineMeters(a.lat, a.lng, b.lat, b.lng) / seconds;
      return MovementInfo(
        speed >= movingSpeedMps ? Movement.moving : Movement.still,
        speed,
      );
    }
  }
  return const MovementInfo(Movement.still, null);
}

enum Trend { closer, farther, steady, unknown }

class TrendInfo {
  const TrendInfo(this.trend, this.deltaMeters);

  final Trend trend;
  final double deltaMeters;
}

/// Compares the distance to the flag now with the latest sample at least 10 s back.
TrendInfo trendToFlag(List<Sample> samples, LiveMeetup? meetup) {
  if (meetup == null || samples.length < 2) {
    return const TrendInfo(Trend.unknown, 0);
  }
  final latest = samples.last;
  Sample? reference;
  for (final s in samples.reversed) {
    if (latest.at.difference(s.at) >= _trendMinGap) {
      reference = s;
      break;
    }
  }
  if (reference == null) return const TrendInfo(Trend.unknown, 0);
  final now = haversineMeters(latest.lat, latest.lng, meetup.lat, meetup.lng);
  final before = haversineMeters(
    reference.lat,
    reference.lng,
    meetup.lat,
    meetup.lng,
  );
  final delta = now - before;
  if (delta <= -_trendSteadyMeters) return TrendInfo(Trend.closer, delta);
  if (delta >= _trendSteadyMeters) return TrendInfo(Trend.farther, delta);
  return TrendInfo(Trend.steady, delta);
}

bool hasArrived(double lat, double lng, LiveMeetup? meetup) =>
    meetup != null &&
    haversineMeters(lat, lng, meetup.lat, meetup.lng) <= arrivedMeters;

/// Whether to announce the flag: it must be new on this device (different id from
/// the last one seen) and not planted by the viewer. The first look only records it.
bool shouldAnnounceMeetup({
  required LiveMeetup? meetup,
  required String? lastSeenId,
  required String? selfId,
  required bool isFirstLook,
}) {
  if (meetup == null || isFirstLook) return false;
  if (meetup.id == lastSeenId) return false;
  return meetup.setByUserId != selfId;
}

/// Who a member is, as far as the trip's member list knows.
class MemberIdentity {
  const MemberIdentity({
    required this.userId,
    this.displayName,
    this.email,
    this.avatarUrl,
  });

  final String userId;
  final String? displayName;
  final String? email;
  final String? avatarUrl;
}

class MemberView {
  const MemberView({
    required this.userId,
    required this.name,
    required this.initial,
    required this.color,
    required this.isSelf,
    required this.lat,
    required this.lng,
    required this.stale,
    required this.ageSeconds,
    required this.movement,
    required this.trend,
    required this.arrived,
    this.headingDeg,
    this.speedMps,
    this.distanceM,
    this.durationS,
    this.isRoute,
  });

  final String userId;
  final String name;
  final String initial;
  final int color;
  final bool isSelf;
  final double lat;
  final double lng;
  final double? headingDeg;
  final bool stale;

  /// Seconds since the last position, by the server's clock.
  final int ageSeconds;
  final Movement movement;
  final double? speedMps;
  final Trend trend;
  final bool arrived;
  final double? distanceM;
  final double? durationS;

  /// True road distance, false straight-line estimate, null when there is no flag.
  final bool? isRoute;
}

String _nameOf(MemberIdentity? identity, String fallback) {
  final display = identity?.displayName?.trim();
  if (display != null && display.isNotEmpty) return display;
  final local = identity?.email?.split('@').first.trim();
  return (local == null || local.isEmpty) ? fallback : local;
}

/// Everything the list and the map need about each sharing member. Yourself comes
/// first. [identities] should list every trip member so colours stay stable.
List<MemberView> buildMemberViews({
  required LiveSnapshot snapshot,
  required List<MemberIdentity> identities,
  required String? selfId,
  required History history,
  required String fallbackName,
}) {
  final byId = {for (final m in identities) m.userId: m};
  final colors = assignMemberColors([
    ...identities.map((m) => m.userId),
    ...snapshot.members.map((m) => m.userId),
  ]);
  final travel = {
    for (final t in snapshot.travel?.members ?? const <TravelMemberInfo>[])
      t.userId: t,
  };
  final meetup = snapshot.meetup;

  final views = <MemberView>[];
  for (final member in snapshot.members) {
    final name = _nameOf(byId[member.userId], fallbackName);
    final samples = history[member.userId] ?? const <Sample>[];
    final movement = movementOf(member, samples);
    final route = travel[member.userId];
    final straight = meetup == null
        ? null
        : haversineMeters(member.lat, member.lng, meetup.lat, meetup.lng);
    views.add(
      MemberView(
        userId: member.userId,
        name: name,
        initial: initialOf(name),
        color: colors[member.userId] ?? 0xFF868E96,
        isSelf: member.userId == selfId,
        lat: member.lat,
        lng: member.lng,
        headingDeg: member.headingDeg,
        stale: member.stale,
        ageSeconds: math.max(
          0,
          snapshot.serverTime.difference(member.updatedAt).inSeconds,
        ),
        movement: movement.state,
        speedMps: movement.speedMps,
        trend: trendToFlag(samples, meetup).trend,
        arrived: hasArrived(member.lat, member.lng, meetup),
        distanceM: route?.distanceM ?? straight,
        durationS: route?.durationS,
        isRoute: meetup == null ? null : (route?.isRoute ?? false),
      ),
    );
  }
  views.sort((a, b) => (b.isSelf ? 1 : 0) - (a.isSelf ? 1 : 0));
  return views;
}
