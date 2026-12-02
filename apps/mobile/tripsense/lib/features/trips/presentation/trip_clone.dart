import '../domain/trips.dart';
import '../domain/trips_repository.dart';

/// Duplicates [source] (same dates and details) and copies its itinerary.
/// A partial copy is kept if copying an item fails: the new trip exists.
Future<Trip> cloneTrip(
  TripsRepository repository,
  Trip source, {
  required String name,
}) async {
  final created = await repository.create(
    NewTrip(
      name: name,
      destinationName: source.destinationName,
      startDate: source.startDate,
      endDate: source.endDate,
      travelerCount: source.travelerCount,
      budgetAmount: source.budgetAmount,
      notes: source.notes,
    ),
  );
  try {
    final from = await repository.itinerary(source.id);
    final to = await repository.itinerary(created.id);
    for (var i = 0; i < from.days.length && i < to.days.length; i++) {
      for (final item in from.days[i].items) {
        await repository.addItem(
          created.id,
          to.days[i].id,
          NewItineraryItem(
            title: item.title,
            type: item.type,
            startTime: item.startTime,
            endTime: item.endTime,
            notes: item.notes,
            placeRef: item.placeRef,
          ),
        );
      }
    }
  } on Object {
    // Returned as-is; the user can finish the copy by hand.
  }
  return created;
}
