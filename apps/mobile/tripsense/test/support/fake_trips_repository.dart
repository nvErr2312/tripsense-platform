import 'package:trip/features/trips/domain/trips.dart';
import 'package:trip/features/trips/domain/trips_repository.dart';

const sampleTrip = Trip(
  id: 't1',
  name: 'Da Nang escape',
  destinationName: 'Da Nang',
  startDate: '2026-12-24',
  endDate: '2026-12-26',
  displayStatus: TripDisplayStatus.upcoming,
  status: TripStatus.confirmed,
  ownerId: 'u1',
  revision: 3,
);

const sampleItem = ItineraryItem(
  id: 'i1',
  dayId: 'd1',
  title: 'My Khe beach',
  type: ItineraryItemType.place,
  startTime: '08:30:00',
  version: 2,
);

/// In-memory [TripsRepository]; records calls and can be told to fail.
class FakeTripsRepository implements TripsRepository {
  List<Trip> trips = [sampleTrip];
  int totalPages = 1;
  Itinerary itineraryData = const Itinerary(
    tripId: 't1',
    revision: 3,
    canEdit: true,
    canManageMembers: true,
    days: [
      ItineraryDay(
        id: 'd1',
        date: '2026-12-24',
        dayNumber: 1,
        items: [sampleItem],
      ),
      ItineraryDay(id: 'd2', date: '2026-12-25', dayNumber: 2, items: []),
    ],
  );
  TripCollaboration collaborationData = const TripCollaboration(
    members: [
      TripMember(
        id: 'm1',
        userId: 'u1',
        role: TripMemberRole.owner,
        displayName: 'Owner',
      ),
      TripMember(
        id: 'm2',
        userId: 'u2',
        role: TripMemberRole.editor,
        email: 'friend@example.com',
      ),
    ],
    pendingInvitations: [],
    currentUserRole: TripMemberRole.owner,
  );
  List<TripInvitation> pending = [];

  Object? error;

  final created = <NewTrip>[];
  final listCalls = <int>[];
  final addedItems = <(String, NewItineraryItem)>[];
  final statusChanges = <(String, ItineraryItemStatus)>[];
  final deletedItems = <String>[];
  final deletedTrips = <String>[];
  final invited = <(String, TripMemberRole)>[];
  final roleChanges = <(String, TripMemberRole)>[];
  final removedMembers = <String>[];
  final responses = <(String, bool)>[];
  final tokenResponses = <(String, bool)>[];
  final updates = <TripStatus?>[];
  var left = 0;

  final reordered = <(String, List<String>)>[];
  final addedPlaces = <(String, String)>[];
  final removedPlaces = <(String, String)>[];
  List<TripPlace> placesData = [];
  Map<String, List<String>> memberships = {};
  Stream<TripChange> changes = const Stream.empty();

  /// When set, each `watchChanges` call gets its own stream (reconnect tests).
  Stream<TripChange> Function(int afterRevision)? changesBuilder;
  final watchCalls = <int>[];
  int itineraryCalls = 0;

  @override
  Future<ItineraryDay> reorderItems(
    String tripId,
    ItineraryDay day,
    List<String> orderedItemIds, {
    int? expectedTripRevision,
  }) async {
    _maybeFail();
    reordered.add((day.id, orderedItemIds));
    final byId = {for (final item in day.items) item.id: item};
    final saved = ItineraryDay(
      id: day.id,
      date: day.date,
      dayNumber: day.dayNumber,
      version: day.version + 1,
      items: [for (final id in orderedItemIds) byId[id]!],
    );
    // Persist like a server would, so a later reload sees the new order.
    itineraryData = Itinerary(
      tripId: itineraryData.tripId,
      revision: itineraryData.revision,
      canEdit: itineraryData.canEdit,
      canManageMembers: itineraryData.canManageMembers,
      days: [for (final d in itineraryData.days) d.id == saved.id ? saved : d],
    );
    return saved;
  }

  @override
  Future<List<TripPlace>> places(String tripId) async {
    _maybeFail();
    return placesData;
  }

  @override
  Future<void> addPlace(String tripId, String placeRef) async {
    _maybeFail();
    addedPlaces.add((tripId, placeRef));
  }

  @override
  Future<void> removePlace(String tripId, String placeRef) async {
    _maybeFail();
    removedPlaces.add((tripId, placeRef));
  }

  @override
  Future<Map<String, List<String>>> placeMemberships(
    List<String> placeRefs,
  ) async {
    _maybeFail();
    return memberships;
  }

  @override
  Stream<TripChange> watchChanges(String tripId, {int afterRevision = 0}) {
    watchCalls.add(afterRevision);
    return changesBuilder?.call(afterRevision) ?? changes;
  }

  void _maybeFail() {
    if (error != null) throw error!;
  }

  @override
  Future<TripPage> list({int page = 0, int size = 20, String? status}) async {
    listCalls.add(page);
    _maybeFail();
    return TripPage(items: trips, page: page, totalPages: totalPages);
  }

  @override
  Future<Trip> get(String tripId) async {
    _maybeFail();
    return trips.firstWhere((t) => t.id == tripId, orElse: () => sampleTrip);
  }

  @override
  Future<Trip> create(NewTrip trip) async {
    _maybeFail();
    created.add(trip);
    final result = Trip(
      id: 'created-1',
      name: trip.name,
      destinationName: trip.destinationName,
      startDate: trip.startDate,
      endDate: trip.endDate,
    );
    trips = [result, ...trips];
    return result;
  }

  @override
  Future<Trip> update(String tripId, {String? name, TripStatus? status}) async {
    _maybeFail();
    updates.add(status);
    return sampleTrip;
  }

  final detailUpdates = <NewTrip>[];
  final itemUpdates = <(String, NewItineraryItem)>[];

  @override
  Future<Trip> updateDetails(String tripId, NewTrip details) async {
    _maybeFail();
    detailUpdates.add(details);
    return sampleTrip;
  }

  @override
  Future<ItineraryItem> updateItem(
    String tripId,
    ItineraryItem item,
    NewItineraryItem changes,
  ) async {
    _maybeFail();
    itemUpdates.add((item.id, changes));
    return item;
  }

  @override
  Future<void> delete(String tripId) async {
    _maybeFail();
    deletedTrips.add(tripId);
  }

  @override
  Future<Itinerary> itinerary(String tripId) async {
    itineraryCalls++;
    _maybeFail();
    return itineraryData;
  }

  @override
  Future<ItineraryItem> addItem(
    String tripId,
    String dayId,
    NewItineraryItem item, {
    int? expectedTripRevision,
  }) async {
    _maybeFail();
    addedItems.add((dayId, item));
    return sampleItem;
  }

  @override
  Future<ItineraryItem> setItemStatus(
    String tripId,
    ItineraryItem item,
    ItineraryItemStatus status,
  ) async {
    _maybeFail();
    statusChanges.add((item.id, status));
    return item;
  }

  @override
  Future<void> deleteItem(
    String tripId,
    ItineraryItem item, {
    int? revision,
  }) async {
    _maybeFail();
    deletedItems.add(item.id);
  }

  @override
  Future<TripCollaboration> collaboration(String tripId) async {
    _maybeFail();
    return collaborationData;
  }

  @override
  Future<TripInvitation> invite(
    String tripId, {
    required String email,
    required TripMemberRole role,
    String? message,
  }) async {
    _maybeFail();
    invited.add((email, role));
    return TripInvitation(
      id: 'inv',
      tripId: tripId,
      tripName: 'x',
      inviteeEmail: email,
      role: role,
      status: TripInvitationStatus.pending,
    );
  }

  @override
  Future<void> changeRole(
    String tripId,
    String memberId,
    TripMemberRole role,
  ) async {
    _maybeFail();
    roleChanges.add((memberId, role));
  }

  @override
  Future<void> removeMember(String tripId, String memberId) async {
    _maybeFail();
    removedMembers.add(memberId);
  }

  @override
  Future<void> leave(String tripId) async {
    _maybeFail();
    left++;
  }

  @override
  Future<List<TripInvitation>> pendingInvitations() async {
    _maybeFail();
    return pending;
  }

  @override
  Future<TripInvitationPreview> previewInvitation(String token) async {
    _maybeFail();
    return const TripInvitationPreview(
      tripName: 'Hue weekend',
      inviteeEmail: 'me@example.com',
      role: TripMemberRole.editor,
      status: TripInvitationStatus.pending,
    );
  }

  @override
  Future<void> respondInvitation(
    String invitationId, {
    required bool accept,
  }) async {
    _maybeFail();
    responses.add((invitationId, accept));
  }

  @override
  Future<void> respondInvitationByToken(
    String token, {
    required bool accept,
  }) async {
    _maybeFail();
    tokenResponses.add((token, accept));
  }
}
