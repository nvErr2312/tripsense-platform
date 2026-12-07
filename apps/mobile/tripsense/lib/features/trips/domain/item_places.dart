import 'dart:math' as math;

import '../../onboarding/domain/onboarding_catalog.dart' show foldVietnamese;
import '../../places/domain/destinations.dart';
import '../../places/domain/place.dart';
import 'trips.dart';

/// What an itinerary item looks like in the real world.
class ItemPlace {
  const ItemPlace({
    this.photoUrl,
    this.location,
    this.rating,
    this.isCafe = false,
  });

  final String? photoUrl;
  final double? rating;
  final GeoPoint? location;
  final bool isCafe;
}

/// What is needed to look an item up; equal queries share one answer.
typedef ItemPlaceQuery = ({
  String? placeRef,
  String name,
  String destination,
  double? lat,
  double? lng,
});

/// A search hit farther than this from the destination is somewhere else.
const maxPlaceDistanceKm = 50.0;

/// Moves and notes are not places, so they are never looked up.
bool hasPlace(ItineraryItemType type) => switch (type) {
  ItineraryItemType.flight ||
  ItineraryItemType.transfer ||
  ItineraryItemType.note => false,
  _ => true,
};

ItemPlaceQuery itemPlaceQuery(ItineraryItem item, String destination) => (
  placeRef: item.placeRef,
  name: (item.placeName ?? item.title).trim(),
  destination: destination.trim(),
  lat: item.lat,
  lng: item.lng,
);

DestinationPreset? presetFor(String destination) {
  final wanted = _plain(destination);
  for (final preset in destinationPresets) {
    if (wanted.contains(_plain(preset.name))) return preset;
  }
  return null;
}

/// Whether a hit found by name can be trusted to be in the destination: close
/// enough to it, or (for a destination we have no point for) naming it.
bool isInDestination(Place place, String destination) {
  final preset = presetFor(destination);
  final point = place.location;
  if (preset != null && point != null) {
    return _km(preset.lat, preset.lng, point.lat, point.lng) <=
        maxPlaceDistanceKm;
  }
  final wanted = _plain(destination.split(',').first);
  if (wanted.isEmpty) return false;
  return _plain('${place.city ?? ''} ${place.address ?? ''}').contains(wanted);
}

/// "Đà Nẵng", "Da Nang" and "danang" are the same destination.
String _plain(String text) =>
    foldVietnamese(text).toLowerCase().replaceAll(RegExp(r's+'), '');

double _km(double lat1, double lng1, double lat2, double lng2) {
  const rad = math.pi / 180;
  final x = (lng2 - lng1) * rad * math.cos((lat1 + lat2) / 2 * rad);
  final y = (lat2 - lat1) * rad;
  return math.sqrt(x * x + y * y) * 6371;
}

/// Each place's number within its day (1, 2, 3…), the same on the list and on
/// the map. Moves and notes are not places, so they get none.
Map<String, int> placeNumbers(List<ItineraryItem> dayItems) {
  var next = 0;
  return {
    for (final item in dayItems)
      if (hasPlace(item.type)) item.id: ++next,
  };
}
