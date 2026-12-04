import 'chat.dart';

/// Direct chat (social-service via the gateway). Every method throws
/// `AppFailure` on error.
abstract interface class ChatRepository {
  Future<ConversationPage> conversations({String? cursor});

  /// Newest page when [beforeSeq] is null; older messages otherwise.
  Future<MessagePage> messages(String conversationId, {String? beforeSeq});

  /// Finds users by display name (needs 2+ characters).
  Future<List<ChatPeer>> searchUsers(String query);

  /// Returns the existing conversation with the user, or a new draft.
  Future<Conversation> open(String recipientId);

  /// [clientMessageId] must be a UUID (the server rejects other formats).
  Future<ChatMessage> send(
    String conversationId, {
    required String clientMessageId,
    required String text,
  });

  Future<void> markRead(String conversationId, String throughSeq);

  Future<Conversation> accept(String conversationId);

  Future<Conversation> decline(String conversationId);

  Future<Conversation> setMuted(String conversationId, {required bool muted});

  Future<void> block(String userId);

  Future<void> unblock(String userId);

  Future<List<ChatPeer>> blockedUsers();

  Future<void> report(
    String conversationId, {
    required String reportedUserId,
    required String reason,
  });

  Future<UnreadSummary> unreadSummary();

  /// Emits once for every `chat.changed` event. Completes when the server
  /// closes the stream; callers reconnect.
  Stream<void> changes();
}
