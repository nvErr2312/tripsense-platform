import '../../places/domain/place.dart';
import '../../trips/domain/trips.dart';

/// Which itinerary places the group map shows.
const allDays = 'all';
const noDays = 'hidden';

/// Two inks, alternating by day. The pin already carries the day number, so
/// colour only helps tell neighbouring days apart; a rainbow would add accent
/// colours the app does not have, and orange belongs to the flag.
const dayColors = [0xFF171717, 0xFF6B6B6B];

int dayColor(int dayNumber) => dayColors[(dayNumber - 1) % dayColors.length];

/// Today's day while the trip is on, otherwise every day.
String defaultDayChoice(Itinerary itinerary, DateTime now) {
  final today =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  for (final day in itinerary.days) {
    if (day.date == today) return day.id;
  }
  return allDays;
}

/// The days the choice asks for.
List<ItineraryDay> chosenDays(Itinerary itinerary, String choice) => [
  for (final day in itinerary.days)
    if (choice == allDays || day.id == choice) day,
];

/// One itinerary place on the group map.
class TripPin {
  const TripPin({
    required this.itemId,
    required this.dayNumber,
    required this.order,
    required this.title,
    required this.point,
    this.type = ItineraryItemType.place,
    this.rating,
    this.isCafe = false,
    this.time,
    this.photoUrl,
  });

  final String itemId;
  final int dayNumber;

  /// Position within its day, counting only items that are places.
  final int order;
  final String title;
  final GeoPoint point;
  final ItineraryItemType type;
  final double? rating;
  final bool isCafe;
  final String? time;
  final String? photoUrl;
}
