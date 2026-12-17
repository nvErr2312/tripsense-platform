/// In-app notifications gathered from several services (no Flutter imports).
library;

enum NotificationKind { tripInvitation, hotel, partner, activity, chat }

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.read,
    this.createdAt,
    this.message,
    this.tripId,
    this.tripName,
    this.inviterName,
    this.invitationId,
    this.eventType,
    this.category,
    this.actorName,
    this.actorAvatarUrl,
    this.actorCount = 1,
    this.targetKind,
    this.targetId,
    this.params = const {},
    this.unreadConversations = 0,
    this.unreadMessages = 0,
  });

  /// Unique across kinds, e.g. `trip-inv-<id>`, `hotel-<id>`, `chat-summary`.
  final String id;
  final NotificationKind kind;
  final bool read;
  final DateTime? createdAt;

  /// Free text from the server (hotel notifications).
  final String? message;
  final String? tripId;
  final String? tripName;
  final String? inviterName;
  final String? invitationId;

  /// Server event name, e.g. `BOOKING_CONFIRMED` or `POST_LIKED`.
  final String? eventType;

  /// `MESSAGES`, `COMMUNITY`, `TRIPS` or `BOOKINGS` for activity items.
  final String? category;
  final String? actorName;
  final String? actorAvatarUrl;

  /// How many people a grouped activity stands for ("Linh and 3 others").
  final int actorCount;

  /// What the item is about, e.g. `POST` or `TRIP`, with its id.
  final String? targetKind;
  final String? targetId;
  final Map<String, String> params;
  final int unreadConversations;
  final int unreadMessages;

  AppNotification asRead() => AppNotification(
    id: id,
    kind: kind,
    read: true,
    createdAt: createdAt,
    message: message,
    tripId: tripId,
    tripName: tripName,
    inviterName: inviterName,
    invitationId: invitationId,
    eventType: eventType,
    category: category,
    actorName: actorName,
    actorAvatarUrl: actorAvatarUrl,
    actorCount: actorCount,
    targetKind: targetKind,
    targetId: targetId,
    params: params,
    unreadConversations: unreadConversations,
    unreadMessages: unreadMessages,
  );
}

/// Newest first; undated items (chat summary) sort to the top.
List<AppNotification> sortNotifications(List<AppNotification> items) {
  final sorted = [...items];
  sorted.sort((a, b) {
    final ad = a.createdAt;
    final bd = b.createdAt;
    if (ad == null && bd == null) return 0;
    if (ad == null) return -1;
    if (bd == null) return 1;
    return bd.compareTo(ad);
  });
  return sorted;
}

/// How many items need attention: unread ones, with the chat summary counted
/// by its unread conversations.
int unreadBadgeCount(List<AppNotification> items) {
  var count = 0;
  for (final item in items) {
    if (item.read) continue;
    count += item.kind == NotificationKind.chat ? item.unreadConversations : 1;
  }
  return count;
}
