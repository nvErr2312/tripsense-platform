/// Trip lifecycle as stored by trip-service.
enum TripStatus { draft, confirmed, cancelled, archived }

/// Status derived from dates, shown to the user.
enum TripDisplayStatus {
  draft,
  upcoming,
  ongoing,
  completed,
  cancelled,
  archived,
}

enum TripMemberRole { owner, editor, viewer }

enum TripInvitationStatus { pending, accepted, declined, expired, cancelled }

enum ItineraryItemType { place, meal, hotel, flight, transfer, activity, note }

enum ItineraryItemStatus { planned, done, skipped, cancelled }

T _enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is! String) return fallback;
  final key = raw.toLowerCase();
  for (final value in values) {
    if (value.name == key) return value;
  }
  return fallback;
}

TripStatus parseTripStatus(Object? raw) =>
    _enumByName(TripStatus.values, raw, TripStatus.draft);

TripDisplayStatus parseDisplayStatus(Object? raw) =>
    _enumByName(TripDisplayStatus.values, raw, TripDisplayStatus.draft);

TripMemberRole parseMemberRole(Object? raw) =>
    _enumByName(TripMemberRole.values, raw, TripMemberRole.viewer);

TripInvitationStatus parseInvitationStatus(Object? raw) =>
    _enumByName(TripInvitationStatus.values, raw, TripInvitationStatus.pending);

ItineraryItemType parseItemType(Object? raw) =>
    _enumByName(ItineraryItemType.values, raw, ItineraryItemType.activity);

ItineraryItemStatus parseItemStatus(Object? raw) =>
    _enumByName(ItineraryItemStatus.values, raw, ItineraryItemStatus.planned);

/// Server wire value of an enum (`UPCOMING`, `OWNER`, ...).
String wireName(Enum value) => value.name.toUpperCase();

class Trip {
  const Trip({
    required this.id,
    required this.name,
    required this.destinationName,
    required this.startDate,
    required this.endDate,
    this.status = TripStatus.draft,
    this.displayStatus = TripDisplayStatus.draft,
    this.ownerId = '',
    this.travelerCount,
    this.budgetAmount,
    this.budgetCurrency,
    this.notes,
    this.coverImageUrl,
    this.revision = 0,
  });

  final String id;
  final String name;
  final String destinationName;

  /// `yyyy-MM-dd`.
  final String startDate;
  final String endDate;
  final TripStatus status;
  final TripDisplayStatus displayStatus;
  final String ownerId;
  final int? travelerCount;
  final num? budgetAmount;
  final String? budgetCurrency;
  final String? notes;
  final String? coverImageUrl;

  /// `aggregateRevision` (falls back to `version`); sent back as
  /// `expectedTripRevision` so concurrent edits are detected.
  final int revision;

  int get dayCount {
    final start = DateTime.tryParse(startDate);
    final end = DateTime.tryParse(endDate);
    if (start == null || end == null) return 0;
    return end.difference(start).inDays + 1;
  }
}

class NewTrip {
  const NewTrip({
    required this.name,
    required this.destinationName,
    required this.startDate,
    required this.endDate,
    this.travelerCount,
    this.budgetAmount,
    this.notes,
  });

  final String name;
  final String destinationName;
  final String startDate;
  final String endDate;
  final int? travelerCount;
  final num? budgetAmount;
  final String? notes;
}

class TripPage {
  const TripPage({
    required this.items,
    required this.page,
    required this.totalPages,
    this.total,
  });

  /// Every trip the traveler has, across pages, when the server says.
  final int? total;

  final List<Trip> items;
  final int page;
  final int totalPages;

  bool get hasMore => page + 1 < totalPages;
}

class ItineraryItem {
  const ItineraryItem({
    required this.id,
    required this.dayId,
    required this.title,
    this.type = ItineraryItemType.activity,
    this.status = ItineraryItemStatus.planned,
    this.startTime,
    this.endTime,
    this.notes,
    this.placeRef,
    this.placeName,
    this.placeAddress,
    this.lat,
    this.lng,
    this.version = 0,
  });

  final String id;
  final String dayId;
  final String title;
  final ItineraryItemType type;
  final ItineraryItemStatus status;

  /// `HH:mm` or `HH:mm:ss`.
  final String? startTime;
  final String? endTime;
  final String? notes;
  final String? placeRef;
  final String? placeName;
  final String? placeAddress;
  final double? lat;
  final double? lng;
  final int version;
}

class ItineraryDay {
  const ItineraryDay({
    required this.id,
    required this.date,
    required this.dayNumber,
    required this.items,
    this.version = 0,
  });

  final String id;
  final String date;
  final int dayNumber;
  final List<ItineraryItem> items;
  final int version;
}

class Itinerary {
  const Itinerary({
    required this.tripId,
    required this.days,
    this.revision = 0,
    this.canEdit = false,
    this.canManageMembers = false,
  });

  final String tripId;
  final List<ItineraryDay> days;
  final int revision;
  final bool canEdit;
  final bool canManageMembers;
}

class NewItineraryItem {
  const NewItineraryItem({
    required this.title,
    this.type = ItineraryItemType.activity,
    this.startTime,
    this.endTime,
    this.notes,
    this.placeRef,
  });

  final String title;
  final ItineraryItemType type;
  final String? startTime;
  final String? endTime;
  final String? notes;
  final String? placeRef;
}

class TripMember {
  const TripMember({
    required this.id,
    required this.userId,
    required this.role,
    this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String userId;
  final TripMemberRole role;
  final String? email;
  final String? displayName;
  final String? avatarUrl;

  String get label => displayName ?? email ?? userId;
}

class TripInvitation {
  const TripInvitation({
    required this.id,
    required this.tripId,
    required this.tripName,
    required this.inviteeEmail,
    required this.role,
    required this.status,
    this.inviterName,
    this.token,
    this.message,
  });

  final String id;
  final String tripId;
  final String tripName;
  final String inviteeEmail;
  final TripMemberRole role;
  final TripInvitationStatus status;
  final String? inviterName;
  final String? token;
  final String? message;
}

class TripCollaboration {
  const TripCollaboration({
    required this.members,
    required this.pendingInvitations,
    required this.currentUserRole,
  });

  final List<TripMember> members;
  final List<TripInvitation> pendingInvitations;

  /// `null` when the user is not a member.
  final TripMemberRole? currentUserRole;

  bool get isOwner => currentUserRole == TripMemberRole.owner;
}

class TripInvitationPreview {
  const TripInvitationPreview({
    required this.tripName,
    required this.inviteeEmail,
    required this.role,
    required this.status,
  });

  final String tripName;
  final String inviteeEmail;
  final TripMemberRole role;
  final TripInvitationStatus status;
}

/// A place saved to a trip (not yet scheduled on a day).
class TripPlace {
  const TripPlace({
    required this.placeRef,
    required this.name,
    this.address,
    this.lat,
    this.lng,
  });

  final String placeRef;
  final String name;
  final String? address;
  final double? lat;
  final double? lng;
}

/// One server-sent change to a trip (`trip-change` event).
class TripChange {
  const TripChange({
    required this.revision,
    required this.type,
    this.actorUserId,
  });

  /// Monotonic trip revision; resume the stream from here.
  final int revision;
  final String type;
  final String? actorUserId;
}
