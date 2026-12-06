import 'dart:async';

import 'package:trip/features/live_location/data/position_source.dart';
import 'package:trip/features/live_location/domain/live_location.dart';
import 'package:trip/features/live_location/domain/live_location_repository.dart';

final t0 = DateTime.utc(2026, 12, 6, 10);

LiveMember liveMember(
  String id, {
  double lat = 16.0544,
  double lng = 108.2022,
  double? speed,
  double? heading,
  bool stale = false,
  DateTime? updatedAt,
}) => LiveMember(
  userId: id,
  lat: lat,
  lng: lng,
  speedMps: speed,
  headingDeg: heading,
  stale: stale,
  updatedAt: updatedAt ?? t0,
  sharingUntil: t0.add(const Duration(hours: 1)),
);

LiveMeetup liveMeetup({
  String id = 'm1',
  String by = 'u2',
  String? label,
  TravelMode mode = TravelMode.moto,
  double lat = 16.0678,
  double lng = 108.2247,
}) => LiveMeetup(
  id: id,
  lat: lat,
  lng: lng,
  label: label,
  travelMode: mode,
  setByUserId: by,
  setAt: t0,
  expiresAt: t0.add(const Duration(hours: 2)),
);

LiveSnapshot liveSnapshot({
  List<LiveMember> members = const [],
  bool sharing = false,
  LiveMeetup? meetup,
  LiveTravel? travel,
}) => LiveSnapshot(
  serverTime: t0.add(const Duration(seconds: 8)),
  members: members,
  self: SelfSharing(
    sharing: sharing,
    until: sharing ? t0.add(const Duration(hours: 1)) : null,
  ),
  meetup: meetup,
  travel: travel,
);

class FakeLiveLocationRepository implements LiveLocationRepository {
  FakeLiveLocationRepository([LiveSnapshot? initial])
    : data = initial ?? liveSnapshot();

  LiveSnapshot data;

  /// What the routes endpoint answers; empty by default.
  LiveRoutes routesData = const LiveRoutes();
  Object? routesError;
  int routesCalls = 0;
  Object? snapshotError;
  Object? sendError;
  int snapshotCalls = 0;
  final started = <int>[];
  int stops = 0;
  final sent = <PositionReport>[];
  final planted =
      <({double lat, double lng, TravelMode mode, String? label})>[];
  int cleared = 0;

  void replace({
    List<LiveMember>? members,
    bool? sharing,
    Object? meetup = _keep,
    LiveTravel? travel,
  }) {
    data = LiveSnapshot(
      serverTime: data.serverTime,
      members: members ?? data.members,
      self: sharing == null
          ? data.self
          : SelfSharing(
              sharing: sharing,
              until: sharing ? t0.add(const Duration(hours: 1)) : null,
            ),
      meetup: identical(meetup, _keep) ? data.meetup : meetup as LiveMeetup?,
      travel: travel ?? data.travel,
    );
  }

  static const _keep = Object();

  @override
  Future<LiveSnapshot> snapshot(String tripId) async {
    snapshotCalls++;
    final error = snapshotError;
    if (error != null) throw error;
    return data;
  }

  @override
  Future<LiveRoutes> routes(String tripId) async {
    routesCalls++;
    final error = routesError;
    if (error != null) throw error;
    return routesData;
  }

  @override
  Future<SharingGrant> startSharing(String tripId, int minutes) async {
    started.add(minutes);
    replace(sharing: true);
    return SharingGrant(
      expiresAt: t0.add(Duration(minutes: minutes)),
      serverTime: t0,
    );
  }

  @override
  Future<void> stopSharing(String tripId) async {
    stops++;
    replace(sharing: false);
  }

  @override
  Future<void> sendPosition(String tripId, PositionReport report) async {
    final error = sendError;
    if (error != null) throw error;
    sent.add(report);
  }

  @override
  Future<LiveMeetup> setMeetup(
    String tripId, {
    required double lat,
    required double lng,
    required TravelMode mode,
    String? label,
  }) async {
    planted.add((lat: lat, lng: lng, mode: mode, label: label));
    final meetup = liveMeetup(
      id: 'planted-${planted.length}',
      by: 'u1',
      label: label,
      mode: mode,
      lat: lat,
      lng: lng,
    );
    replace(meetup: meetup);
    return meetup;
  }

  @override
  Future<void> clearMeetup(String tripId) async {
    cleared++;
    replace(meetup: null);
  }
}

class FakePositionSource implements PositionSource {
  LocationAccess access = LocationAccess.granted;
  int watchCalls = 0;
  final controller = StreamController<PositionReport>.broadcast();

  @override
  Future<LocationAccess> ensureAccess() async => access;

  @override
  Stream<PositionReport> watch() {
    watchCalls++;
    return controller.stream;
  }

  Future<void> emit(double lat, double lng, {double? speed}) async {
    controller.add(PositionReport(lat: lat, lng: lng, speedMps: speed));
    await Future<void>.delayed(Duration.zero);
  }
}
