import '../../trips/domain/trips.dart';

/// Pure calendar helpers (no Flutter, no network).

/// Parses `yyyy-MM-dd` into a local date, or null when malformed.
DateTime? parseDay(String value) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (m == null) return null;
  final year = int.parse(m[1]!);
  final month = int.parse(m[2]!);
  final day = int.parse(m[3]!);
  final date = DateTime(year, month, day);
  // Reject overflow such as 2026-02-31.
  if (date.month != month || date.day != day) return null;
  return date;
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatDay(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

/// Cells of a month grid, Monday first. Leading and trailing cells outside
/// the month are null so the grid is always whole weeks.
List<DateTime?> monthCells(DateTime month) {
  final first = DateTime(month.year, month.month);
  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final leading = first.weekday - 1; // Monday = 1
  final cells = <DateTime?>[
    for (var i = 0; i < leading; i++) null,
    for (var d = 1; d <= daysInMonth; d++) DateTime(month.year, month.month, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

/// Whether [trip] has [day] between its start and end dates (inclusive).
bool tripCoversDay(Trip trip, DateTime day) {
  final start = parseDay(trip.startDate);
  final end = parseDay(trip.endDate);
  if (start == null || end == null) return false;
  final d = dateOnly(day);
  return !d.isBefore(start) && !d.isAfter(end);
}

List<Trip> tripsOnDay(List<Trip> trips, DateTime day) => [
  for (final trip in trips)
    if (tripCoversDay(trip, day)) trip,
];

/// Days of [month] that at least one trip covers (for the dots in the grid).
Set<int> busyDaysOfMonth(List<Trip> trips, DateTime month) {
  final days = <int>{};
  final last = DateTime(month.year, month.month + 1, 0).day;
  for (var d = 1; d <= last; d++) {
    final day = DateTime(month.year, month.month, d);
    if (trips.any((t) => tripCoversDay(t, day))) days.add(d);
  }
  return days;
}

/// Itinerary items scheduled on [day] across a trip's itinerary.
List<ItineraryItem> itemsOnDay(Itinerary itinerary, DateTime day) {
  final key = formatDay(day);
  return [
    for (final d in itinerary.days)
      if (d.date.startsWith(key)) ...d.items,
  ];
}

/// A trip item on a calendar day, with the trip it belongs to.
class CalendarEntry {
  const CalendarEntry({required this.trip, required this.item});

  final Trip trip;
  final ItineraryItem item;
}
