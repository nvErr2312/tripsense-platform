/// Direct-message domain (social-service chat), no Flutter imports.
library;

enum ConversationState { draft, pending, active, declined }

enum RequestDirection { none, incoming, outgoing }

enum ChatMessageType { text, sharedTrip, reservationOffer }

enum ChatMessageStatus { sending, sent, delivered, read, failed }

ConversationState parseConversationState(Object? raw) => switch (raw) {
  'DRAFT' => ConversationState.draft,
  'PENDING' => ConversationState.pending,
  'DECLINED' => ConversationState.declined,
  _ => ConversationState.active,
};

RequestDirection parseRequestDirection(Object? raw) => switch (raw) {
  'INCOMING' => RequestDirection.incoming,
  'OUTGOING' => RequestDirection.outgoing,
  _ => RequestDirection.none,
};

ChatMessageType parseMessageType(Object? raw) => switch (raw) {
  'SHARED_TRIP' => ChatMessageType.sharedTrip,
  'RESERVATION_OFFER' => ChatMessageType.reservationOffer,
  _ => ChatMessageType.text,
};

ChatMessageStatus parseMessageStatus(Object? raw) => switch (raw) {
  'read' || 'READ' => ChatMessageStatus.read,
  'delivered' || 'DELIVERED' => ChatMessageStatus.delivered,
  _ => ChatMessageStatus.sent,
};

class ChatPeer {
  const ChatPeer({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
}

class SharedTripPreview {
  const SharedTripPreview({
    required this.id,
    this.title,
    this.location,
    this.durationDays,
    this.coverImage,
    this.available = true,
  });

  final String id;
  final String? title;
  final String? location;
  final int? durationDays;
  final String? coverImage;
  final bool available;
}

class OfferPreview {
  const OfferPreview({
    required this.id,
    required this.title,
    this.businessType,
    this.status,
  });

  final String id;
  final String title;
  final String? businessType;
  final String? status;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.clientMessageId,
    required this.conversationId,
    required this.seq,
    required this.senderId,
    required this.type,
    required this.createdAt,
    this.text = '',
    this.status = ChatMessageStatus.sent,
    this.sharedTrip,
    this.offer,
  });

  final String id;

  /// Client-generated id used to de-duplicate retries and optimistic sends.
  final String clientMessageId;
  final String conversationId;

  /// Server sequence (a numeric string, ordered within a conversation).
  final String seq;
  final String senderId;
  final ChatMessageType type;
  final String text;
  final DateTime createdAt;
  final ChatMessageStatus status;
  final SharedTripPreview? sharedTrip;
  final OfferPreview? offer;

  /// Numeric sequence, or 0 for optimistic (not yet sent) messages.
  int get seqNumber => int.tryParse(seq) ?? 0;

  ChatMessage copyWith({ChatMessageStatus? status}) => ChatMessage(
    id: id,
    clientMessageId: clientMessageId,
    conversationId: conversationId,
    seq: seq,
    senderId: senderId,
    type: type,
    createdAt: createdAt,
    text: text,
    status: status ?? this.status,
    sharedTrip: sharedTrip,
    offer: offer,
  );

  /// Text to show in a conversation preview line.
  String get previewText => switch (type) {
    ChatMessageType.text => text,
    ChatMessageType.sharedTrip => sharedTrip?.title ?? '',
    ChatMessageType.reservationOffer => offer?.title ?? '',
  };
}

class Conversation {
  const Conversation({
    required this.id,
    required this.peer,
    required this.state,
    required this.requestDirection,
    required this.updatedAt,
    this.lastMessage,
    this.unreadCount = 0,
    this.muted = false,
    this.online = false,
  });

  final String id;
  final ChatPeer peer;
  final ConversationState state;
  final RequestDirection requestDirection;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final bool muted;
  final DateTime updatedAt;
  final bool online;

  bool get isIncomingRequest =>
      state == ConversationState.pending &&
      requestDirection == RequestDirection.incoming;

  bool get isOutgoingRequest =>
      state == ConversationState.pending &&
      requestDirection == RequestDirection.outgoing;

  Conversation copyWith({
    ConversationState? state,
    int? unreadCount,
    bool? muted,
  }) => Conversation(
    id: id,
    peer: peer,
    state: state ?? this.state,
    requestDirection: requestDirection,
    updatedAt: updatedAt,
    lastMessage: lastMessage,
    unreadCount: unreadCount ?? this.unreadCount,
    muted: muted ?? this.muted,
    online: online,
  );
}

class ConversationPage {
  const ConversationPage({required this.items, this.nextCursor});

  final List<Conversation> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;
}

class MessagePage {
  const MessagePage({required this.items, this.nextCursor});

  /// Oldest first.
  final List<ChatMessage> items;

  /// Pass as `beforeSeq` to load older messages; null when there are none.
  final String? nextCursor;
}

class UnreadSummary {
  const UnreadSummary({this.conversations = 0, this.messages = 0});

  final int conversations;
  final int messages;
}
