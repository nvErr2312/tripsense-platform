import 'trips.dart';

/// Trips, itinerary and collaboration (trip-service via the gateway).
/// Every method throws `AppFailure` on error.
abstract interface class TripsRepository {
  Future<TripPage> list({int page = 0, int size = 20, String? status});

  Future<Trip> get(String tripId);

  Future<Trip> create(NewTrip trip);

  Future<Trip> update(String tripId, {String? name, TripStatus? status});

  /// Saves the edited details of a trip. Shortening the dates is refused
  /// by the server while the removed days still have items.
  Future<Trip> updateDetails(String tripId, NewTrip details);

  Future<void> delete(String tripId);

  Future<Itinerary> itinerary(String tripId);

  Future<ItineraryItem> addItem(
    String tripId,
    String dayId,
    NewItineraryItem item, {
    int? expectedTripRevision,
  });

  Future<ItineraryItem> setItemStatus(
    String tripId,
    ItineraryItem item,
    ItineraryItemStatus status,
  );

  /// Changes type, title, times and notes of an item.
  Future<ItineraryItem> updateItem(
    String tripId,
    ItineraryItem item,
    NewItineraryItem changes,
  );

  Future<void> deleteItem(String tripId, ItineraryItem item, {int? revision});

  /// Persists a new order for the items of one day. [dayVersion] is the
  /// day's current version (optimistic lock). Returns the updated day.
  Future<ItineraryDay> reorderItems(
    String tripId,
    ItineraryDay day,
    List<String> orderedItemIds, {
    int? expectedTripRevision,
  });

  /// Places saved to the trip (without a day).
  Future<List<TripPlace>> places(String tripId);

  Future<void> addPlace(String tripId, String placeRef);

  Future<void> removePlace(String tripId, String placeRef);

  /// Which of the user's trips already contain each place (keyed by ref).
  Future<Map<String, List<String>>> placeMemberships(List<String> placeRefs);

  /// Live changes of a trip (SSE). Completes when the server closes the
  /// stream; callers reconnect from the last seen revision.
  Stream<TripChange> watchChanges(String tripId, {int afterRevision = 0});

  Future<TripCollaboration> collaboration(String tripId);

  Future<TripInvitation> invite(
    String tripId, {
    required String email,
    required TripMemberRole role,
    String? message,
  });

  Future<void> changeRole(String tripId, String memberId, TripMemberRole role);

  Future<void> removeMember(String tripId, String memberId);

  Future<void> leave(String tripId);

  Future<List<TripInvitation>> pendingInvitations();

  Future<TripInvitationPreview> previewInvitation(String token);

  Future<void> respondInvitation(String invitationId, {required bool accept});

  Future<void> respondInvitationByToken(String token, {required bool accept});
}
