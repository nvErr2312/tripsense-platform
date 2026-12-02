import 'dart:async';

import 'package:trip/features/chat/domain/chat.dart';
import 'package:trip/features/chat/domain/chat_repository.dart';

ChatMessage chatMessage({
  String id = 'm1',
  String clientId = 'c1',
  String conversationId = 'conv1',
  int seq = 1,
  String sender = 'u2',
  String text = 'Hello there',
  ChatMessageType type = ChatMessageType.text,
  SharedTripPreview? trip,
}) => ChatMessage(
  id: id,
  clientMessageId: clientId,
  conversationId: conversationId,
  seq: '$seq',
  senderId: sender,
  type: type,
  text: text,
  createdAt: DateTime(2026, 11, 24, 10, 30),
  sharedTrip: trip,
);

Conversation conversation({
  String id = 'conv1',
  String name = 'Bob',
  ConversationState state = ConversationState.active,
  RequestDirection direction = RequestDirection.none,
  int unread = 0,
  ChatMessage? last,
}) => Conversation(
  id: id,
  peer: ChatPeer(userId: 'peer-$id', displayName: name),
  state: state,
  requestDirection: direction,
  updatedAt: DateTime(2026, 11, 24, 10, 30),
  unreadCount: unread,
  lastMessage: last,
);

/// In-memory [ChatRepository]; records calls and can be told to fail.
class FakeChatRepository implements ChatRepository {
  List<Conversation> conversationsData = [conversation(last: chatMessage())];
  List<ChatMessage> messagesData = [chatMessage()];
  List<ChatPeer> people = const [
    ChatPeer(userId: 'p1', displayName: 'Bob Builder'),
  ];
  List<ChatPeer> blocked = [];
  Object? error;
  Object? sendError;
  final sent = <String>[];
  final reads = <String>[];
  final accepted = <String>[];
  final declined = <String>[];
  final blockedIds = <String>[];
  final unblockedIds = <String>[];
  final reports = <String>[];
  final opened = <String>[];
  final muted = <String, bool>{};
  UnreadSummary unread = const UnreadSummary();
  final changeController = StreamController<void>.broadcast();

  void _maybeFail() {
    if (error != null) throw error!;
  }

  @override
  Future<ConversationPage> conversations({String? cursor}) async {
    _maybeFail();
    return ConversationPage(items: conversationsData);
  }

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? beforeSeq,
  }) async {
    _maybeFail();
    return MessagePage(items: messagesData);
  }

  @override
  Future<List<ChatPeer>> searchUsers(String query) async {
    _maybeFail();
    return people;
  }

  @override
  Future<Conversation> open(String recipientId) async {
    _maybeFail();
    opened.add(recipientId);
    return conversation(id: 'new-conv', name: 'Bob Builder');
  }

  @override
  Future<ChatMessage> send(
    String conversationId, {
    required String clientMessageId,
    required String text,
  }) async {
    if (sendError != null) throw sendError!;
    sent.add(text);
    return chatMessage(
      id: 'srv-${sent.length}',
      clientId: clientMessageId,
      seq: 100 + sent.length,
      sender: 'u1',
      text: text,
    );
  }

  @override
  Future<void> markRead(String conversationId, String throughSeq) async {
    reads.add(throughSeq);
  }

  @override
  Future<Conversation> accept(String conversationId) async {
    _maybeFail();
    accepted.add(conversationId);
    return conversation(id: conversationId);
  }

  @override
  Future<Conversation> decline(String conversationId) async {
    _maybeFail();
    declined.add(conversationId);
    return conversation(id: conversationId, state: ConversationState.declined);
  }

  @override
  Future<Conversation> setMuted(
    String conversationId, {
    required bool muted,
  }) async {
    this.muted[conversationId] = muted;
    return conversation(id: conversationId);
  }

  @override
  Future<void> block(String userId) async => blockedIds.add(userId);

  @override
  Future<void> unblock(String userId) async {
    unblockedIds.add(userId);
    blocked = [
      for (final p in blocked)
        if (p.userId != userId) p,
    ];
  }

  @override
  Future<List<ChatPeer>> blockedUsers() async => blocked;

  @override
  Future<void> report(
    String conversationId, {
    required String reportedUserId,
    required String reason,
  }) async => reports.add(reason);

  @override
  Future<UnreadSummary> unreadSummary() async => unread;

  @override
  Stream<void> changes() => changeController.stream;
}
