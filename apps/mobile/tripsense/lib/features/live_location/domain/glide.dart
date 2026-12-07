/// Slides a marker from where it is drawn to its newest position, so a dot moves
/// instead of jumping between two fixes.
library;

import 'live_location_logic.dart';

/// Farther than this the marker jumps: sliding across a town would mislead.
const glideSnapMeters = 300.0;

class Glide {
  Glide(this._to) : _from = _to;

  ({double lat, double lng}) _from;
  ({double lat, double lng}) _to;
  DateTime _start = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _length = Duration.zero;

  ({double lat, double lng}) get target => _to;

  /// Starts moving towards [to] from wherever the marker is at [now].
  void moveTo(({double lat, double lng}) to, DateTime now, Duration length) {
    if (to == _to) return;
    final here = at(now);
    final jump =
        haversineMeters(here.lat, here.lng, to.lat, to.lng) > glideSnapMeters;
    _from = jump ? to : here;
    _to = to;
    _start = now;
    _length = jump ? Duration.zero : length;
  }

  bool movingAt(DateTime now) => now.difference(_start) < _length;

  ({double lat, double lng}) at(DateTime now) {
    if (!movingAt(now)) return _to;
    final t = (now.difference(_start).inMicroseconds / _length.inMicroseconds)
        .clamp(0.0, 1.0);
    return (
      lat: _from.lat + (_to.lat - _from.lat) * t,
      lng: _from.lng + (_to.lng - _from.lng) * t,
    );
  }
}
