import 'dart:math' as math;

import '../../collections/domain/collections.dart';
import 'place.dart';

/// Pure helpers behind the place actions (directions, nearby, saved search).
/// UI wiring lives in the screens; nothing here touches the network.

/// External maps link that opens turn-by-turn directions to [place].
/// Returns null when the place has no usable coordinates or name.
Uri? directionsUri(Place place, {GeoPoint? from}) {
  final target = place.location;
  final String? destination = target != null
      ? '${target.lat},${target.lng}'
      : (place.name.trim().isEmpty ? null : place.name.trim());
  if (destination == null) return null;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'travelmode': 'driving',
    if (from != null) 'origin': '${from.lat},${from.lng}',
  });
}

/// Great-circle distance in metres.
double distanceMeters(GeoPoint a, GeoPoint b) {
  const radius = 6371000.0;
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * radius * math.asin(math.sqrt(h));
}

/// "850 m" / "2.4 km".
String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0)} km';

const _foldGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<int, String> _foldMap = {
  for (final e in _foldGroups.entries)
    for (final rune in e.value.runes) rune: e.key,
};

String _fold(String value) {
  final out = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    out.write(_foldMap[rune] ?? String.fromCharCode(rune));
  }
  return out.toString();
}

/// Client-side search inside already-loaded saved places (name, address,
/// city, district), ignoring case and Vietnamese diacritics.
List<SavedPlaceItem> filterSaved(List<SavedPlaceItem> items, String query) {
  final needle = _fold(query.trim());
  if (needle.isEmpty) return items;
  return [
    for (final item in items)
      if (_fold(
        [
          item.place.name,
          item.place.address,
          item.place.city,
          item.place.district,
        ].whereType<String>().join(' '),
      ).contains(needle))
        item,
  ];
}

/// Next page size for the explore feed, which the API only bounds by
/// `limit`: grow in steps, capped, so "load more" works without a cursor.
int nextFeedLimit(int current, {int step = 20, int max = 100}) =>
    math.min(current + step, max);
