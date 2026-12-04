import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/gateway_client.dart';
import '../../../core/network/sse.dart';
import '../domain/chat.dart';
import '../domain/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepositoryImpl(ref.watch(gatewayClientProvider)),
);

const _base = '/api/social/chat';

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _id(String value) => Uri.encodeComponent(value);

DateTime _time(Object? value) =>
    DateTime.tryParse('${value ?? ''}')?.toLocal() ??
    DateTime.fromMillisecondsSinceEpoch(0);

ChatPeer peerFromJson(Map<String, dynamic> json) => ChatPeer(
  userId: _text(json['userId']) ?? '',
  displayName: _text(json['displayName']) ?? '',
  avatarUrl: _text(json['avatarUrl']),
);

ChatMessage messageFromJson(Map<String, dynamic> json) {
  final trip = json['sharedTrip'];
  final offer = json['offer'];
  return ChatMessage(
    id: _text(json['id']) ?? '',
    clientMessageId: _text(json['clientMessageId']) ?? '',
    conversationId: _text(json['conversationId']) ?? '',
    seq: _text(json['seq']) ?? '0',
    senderId: _text(json['senderId']) ?? '',
    type: parseMessageType(json['type']),
    text: _text(json['text']) ?? '',
    createdAt: _time(json['createdAt']),
    status: parseMessageStatus(json['status']),
    sharedTrip: trip is Map
        ? SharedTripPreview(
            id: _text(trip['id']) ?? '',
            title: _text(trip['title']),
            location: _text(trip['location']),
            durationDays: trip['durationDays'] is num
                ? (trip['durationDays'] as num).toInt()
                : null,
            coverImage: _text(trip['coverImage']),
            available: trip['available'] != false,
          )
        : null,
    offer: offer is Map
        ? OfferPreview(
            id: _text(offer['id']) ?? _text(offer['offerId']) ?? '',
            title: _text(offer['itemTitle']) ?? '',
            businessType: _text(offer['businessType']),
            status: _text(offer['status']),
          )
        : null,
  );
}

Conversation conversationFromJson(Map<String, dynamic> json) {
  final last = json['lastMessage'];
  return Conversation(
    id: _text(json['id']) ?? '',
    peer: peerFromJson(asJsonMap(json['peer'])),
    state: parseConversationState(json['state']),
    requestDirection: parseRequestDirection(json['requestDirection']),
    lastMessage: last is Map ? messageFromJson(asJsonMap(last)) : null,
    unreadCount: json['unreadCount'] is num
        ? (json['unreadCount'] as num).toInt()
        : 0,
    muted: json['muted'] == true,
    updatedAt: _time(json['updatedAt']),
    online: json['online'] == true,
  );
}

class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._dio);

  final Dio _dio;

  Map<String, dynamic> _data(Response<Map<String, dynamic>> response) =>
      asJsonMap(response.data?['data']);

  @override
  Future<ConversationPage> conversations({String? cursor}) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '$_base/conversations',
          queryParameters: {'filter': 'all', 'limit': 50, 'cursor': ?cursor},
        );
        final data = _data(response);
        return ConversationPage(
          items: [
            for (final item in asJsonList(data['items']))
              conversationFromJson(item),
          ],
          nextCursor: _text(data['nextCursor']),
        );
      });

  @override
  Future<MessagePage> messages(String conversationId, {String? beforeSeq}) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '$_base/conversations/${_id(conversationId)}/messages',
          queryParameters: {'limit': 50, 'beforeSeq': ?beforeSeq},
        );
        final data = _data(response);
        final items = [
          for (final item in asJsonList(data['items'])) messageFromJson(item),
        ]..sort((a, b) => a.seqNumber.compareTo(b.seqNumber));
        return MessagePage(items: items, nextCursor: _text(data['nextCursor']));
      });

  @override
  Future<List<ChatPeer>> searchUsers(String query) => guardApi(() async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    final response = await _dio.get<Map<String, dynamic>>(
      '$_base/users',
      queryParameters: {'query': trimmed, 'limit': 10},
    );
    return [
      for (final item in asJsonList(response.data?['data'])) peerFromJson(item),
    ];
  });

  @override
  Future<Conversation> open(String recipientId) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_base/conversations',
      data: {'recipientId': recipientId},
    );
    return conversationFromJson(_data(response));
  });

  @override
  Future<ChatMessage> send(
    String conversationId, {
    required String clientMessageId,
    required String text,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$_base/conversations/${_id(conversationId)}/messages',
      data: {'clientMessageId': clientMessageId, 'type': 'TEXT', 'text': text},
    );
    return messageFromJson(_data(response));
  });

  @override
  Future<void> markRead(String conversationId, String throughSeq) =>
      guardApi(() async {
        await _dio.put<Object?>(
          '$_base/conversations/${_id(conversationId)}/read',
          data: {'throughSeq': throughSeq},
        );
      });

  Future<Conversation> _post(String conversationId, String action) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '$_base/conversations/${_id(conversationId)}/$action',
        );
        return conversationFromJson(_data(response));
      });

  @override
  Future<Conversation> accept(String conversationId) =>
      _post(conversationId, 'accept');

  @override
  Future<Conversation> decline(String conversationId) =>
      _post(conversationId, 'decline');

  @override
  Future<Conversation> setMuted(String conversationId, {required bool muted}) =>
      guardApi(() async {
        final response = await _dio.put<Map<String, dynamic>>(
          '$_base/conversations/${_id(conversationId)}/mute',
          data: {'muted': muted},
        );
        return conversationFromJson(_data(response));
      });

  @override
  Future<void> block(String userId) => guardApi(() async {
    await _dio.post<Object?>('$_base/blocks', data: {'targetUserId': userId});
  });

  @override
  Future<void> unblock(String userId) => guardApi(() async {
    await _dio.delete<Object?>('$_base/blocks/${_id(userId)}');
  });

  @override
  Future<List<ChatPeer>> blockedUsers() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_base/blocks',
      queryParameters: const {'limit': 50},
    );
    return [
      for (final item in asJsonList(_data(response)['items']))
        peerFromJson(item),
    ];
  });

  @override
  Future<void> report(
    String conversationId, {
    required String reportedUserId,
    required String reason,
  }) => guardApi(() async {
    await _dio.post<Object?>(
      '$_base/conversations/${_id(conversationId)}/reports',
      data: {'reportedUserId': reportedUserId, 'reason': reason},
    );
  });

  @override
  Future<UnreadSummary> unreadSummary() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_base/unread-summary',
    );
    final data = _data(response);
    int number(Object? v) => v is num ? v.toInt() : 0;
    return UnreadSummary(
      conversations: number(data['unreadConversationsCount']),
      messages: number(data['totalUnreadMessages']),
    );
  });

  @override
  Stream<void> changes() async* {
    try {
      await for (final event in openSse(_dio, '$_base/events')) {
        if (event.event == 'chat.changed') yield null;
      }
    } on DioException catch (error) {
      throw normalizeDioFailure(error);
    }
  }
}
