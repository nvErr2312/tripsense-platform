import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/gateway_client.dart';
import '../../chat/data/chat_repository_impl.dart';
import '../../chat/domain/chat_repository.dart';
import '../../trips/data/trips_repository_impl.dart';
import '../../trips/domain/trips_repository.dart';
import '../domain/notifications.dart';
import '../domain/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepositoryImpl(
    dio: ref.watch(gatewayClientProvider),
    trips: ref.watch(tripsRepositoryProvider),
    chat: ref.watch(chatRepositoryProvider),
  ),
);

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Reads a field that the server may spell snake_case or camelCase.
Object? _field(Map<String, dynamic> json, String camel, String snake) =>
    json[camel] ?? json[snake];

/// Reads one item of `/api/social/notifications` or of its event stream.
AppNotification activityNotificationFromJson(Map<String, dynamic> json) {
  final actor = json['actor'];
  final target = json['target'];
  final params = json['params'];
  return AppNotification(
    id: 'activity-${_text(json['id']) ?? ''}',
    kind: NotificationKind.activity,
    read: json['readAt'] != null,
    createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}')?.toLocal(),
    eventType: _text(json['type']),
    category: _text(json['category']),
    actorName: actor is Map ? _text(actor['displayName']) : null,
    actorAvatarUrl: actor is Map ? _text(actor['avatarUrl']) : null,
    actorCount: json['actorCount'] is num
        ? (json['actorCount'] as num).toInt()
        : 1,
    targetKind: target is Map ? _text(target['kind']) : null,
    targetId: target is Map ? _text(target['id']) : null,
    params: params is Map
        ? {
            for (final e in params.entries)
              if (e.value != null) '${e.key}': '${e.value}',
          }
        : const {},
  );
}

AppNotification partnerNotificationFromJson(Map<String, dynamic> json) =>
    AppNotification(
      id: 'partner-${_text(json['id']) ?? ''}',
      kind: NotificationKind.partner,
      read: _field(json, 'readAt', 'read_at') != null,
      createdAt: DateTime.tryParse(
        '${_field(json, 'createdAt', 'created_at') ?? ''}',
      )?.toLocal(),
      message: _text(json['message']),
      eventType: _text(_field(json, 'eventType', 'event_type')),
    );

AppNotification hotelNotificationFromJson(Map<String, dynamic> json) {
  final id = _text(json['id']) ?? '';
  return AppNotification(
    id: 'hotel-$id',
    kind: NotificationKind.hotel,
    targetId: _text(_field(json, 'aggregateId', 'aggregate_id')),
    read: _field(json, 'readAt', 'read_at') != null,
    createdAt: DateTime.tryParse(
      '${_field(json, 'createdAt', 'created_at') ?? ''}',
    )?.toLocal(),
    message: _text(json['message']),
    eventType: _text(_field(json, 'eventType', 'event_type')),
  );
}

class NotificationsRepositoryImpl implements NotificationsRepository {
  NotificationsRepositoryImpl({
    required this._dio,
    required this._trips,
    required this._chat,
  });

  final Dio _dio;
  final TripsRepository _trips;
  final ChatRepository _chat;

  Future<List<AppNotification>> _invitations() async {
    final pending = await _trips.pendingInvitations();
    return [
      for (final inv in pending)
        AppNotification(
          id: 'trip-inv-${inv.id}',
          kind: NotificationKind.tripInvitation,
          read: false,
          tripId: inv.tripId,
          tripName: inv.tripName,
          inviterName: inv.inviterName,
          invitationId: inv.id,
          message: inv.message,
        ),
    ];
  }

  Future<List<AppNotification>> _hotel() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/hotels/notifications',
    );
    return [
      for (final item in asJsonList(response.data?['data']))
        hotelNotificationFromJson(item),
    ];
  });

  Future<List<AppNotification>> _partner() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/partners/notifications',
    );
    return [
      for (final item in asJsonList(response.data?['data']))
        partnerNotificationFromJson(item),
    ];
  });

  Future<List<AppNotification>> _activity() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/social/notifications',
      queryParameters: {'limit': 50},
    );
    final data = response.data?['data'];
    return [
      for (final item in asJsonList(data is Map ? data['items'] : null))
        activityNotificationFromJson(item),
    ];
  });

  Future<List<AppNotification>> _chatSummary() async {
    final summary = await _chat.unreadSummary();
    if (summary.conversations <= 0) return const [];
    return [
      AppNotification(
        id: 'chat-summary',
        kind: NotificationKind.chat,
        read: false,
        unreadConversations: summary.conversations,
        unreadMessages: summary.messages,
      ),
    ];
  }

  /// One source failing must not hide the others; fail only when all fail.
  @override
  Future<List<AppNotification>> load() async {
    final results = await Future.wait([
      _settle(_invitations),
      _settle(_activity),
      _settle(_hotel),
      _settle(_partner),
      _settle(_chatSummary),
    ]);
    final failures = [
      for (final r in results)
        if (r.failure != null) r.failure!,
    ];
    if (failures.length == results.length) throw failures.first;
    return sortNotifications([for (final r in results) ...r.items]);
  }

  Future<({List<AppNotification> items, AppFailure? failure})> _settle(
    Future<List<AppNotification>> Function() source,
  ) async {
    try {
      return (items: await source(), failure: null);
    } on AppFailure catch (failure) {
      return (items: const <AppNotification>[], failure: failure);
    }
  }

  static const _readable = {
    NotificationKind.activity: ('activity-', '/api/social/notifications'),
    NotificationKind.hotel: ('hotel-', '/api/hotels/notifications'),
    NotificationKind.partner: ('partner-', '/api/partners/notifications'),
  };

  @override
  Future<void> markRead(AppNotification notification) => guardApi(() async {
    final source = _readable[notification.kind];
    if (source == null) return;
    final (prefix, path) = source;
    final id = Uri.encodeComponent(notification.id.substring(prefix.length));
    await _dio.post<Object?>('$path/$id/read');
  });

  @override
  Future<void> markAllRead() async {
    final results = await Future.wait([
      for (final (_, path) in _readable.values)
        _settle(
          () => guardApi(() async {
            await _dio.post<Object?>('$path/read-all');
            return const <AppNotification>[];
          }),
        ),
    ]);
    for (final result in results) {
      if (result.failure != null) throw result.failure!;
    }
  }
}
