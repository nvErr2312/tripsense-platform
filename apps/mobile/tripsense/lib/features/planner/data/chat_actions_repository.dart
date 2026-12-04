import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';

/// Rename a conversation and link it to a trip (same endpoints as the web).
class ChatActionsRepository {
  ChatActionsRepository(this._dio);

  final Dio _dio;

  String _chat(String chatId) => '/api/ai/chats/${Uri.encodeComponent(chatId)}';

  Future<void> rename(String chatId, String title) => guardApi(
    () => _dio.patch<Object?>(_chat(chatId), data: {'title': title.trim()}),
  );

  Future<void> linkTrip(String chatId, String tripId) => guardApi(
    () => _dio.put<Object?>(
      '${_chat(chatId)}/trip',
      data: {'tripId': tripId, 'expectedTripId': null},
    ),
  );
}

final chatActionsRepositoryProvider = Provider<ChatActionsRepository>(
  (ref) => ChatActionsRepository(ref.watch(gatewayClientProvider)),
);
