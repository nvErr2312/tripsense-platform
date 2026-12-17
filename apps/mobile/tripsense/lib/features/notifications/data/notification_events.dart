import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';
import '../../../core/network/sse.dart';
import '../domain/notifications.dart';
import 'notifications_repository_impl.dart';

/// One event from the notification stream.
class NotificationEvent {
  const NotificationEvent({required this.notification, required this.silent});

  final AppNotification notification;

  /// The traveler switched this group off: refresh counts, show no banner.
  final bool silent;
}

/// Null for heartbeats and for payloads this app version cannot read.
NotificationEvent? notificationEventFromSse(SseEvent event) {
  if (event.event != 'notification.created') return null;
  try {
    final json = jsonDecode(event.data);
    if (json is! Map || json['notification'] is! Map) return null;
    return NotificationEvent(
      notification: activityNotificationFromJson(
        Map<String, dynamic>.from(json['notification'] as Map),
      ),
      silent: json['silent'] == true,
    );
  } on FormatException {
    return null;
  }
}

typedef NotificationStreamFactory =
    Stream<NotificationEvent> Function(void Function() onReconnect);

/// Opens the live stream. It reconnects with backoff until the subscription is
/// cancelled, and calls `onReconnect` so the caller can fetch what it missed.
final notificationStreamProvider = Provider<NotificationStreamFactory>((ref) {
  return (onReconnect) {
    late final StreamController<NotificationEvent> controller;
    CancelToken? cancel;
    var closed = false;

    Future<void> run() async {
      var backoff = const Duration(seconds: 2);
      var first = true;
      while (!closed) {
        cancel = CancelToken();
        if (!first) onReconnect();
        first = false;
        try {
          await for (final raw in openSse(
            ref.read(gatewayClientProvider),
            '/api/social/notifications/events',
            cancelToken: cancel,
          )) {
            backoff = const Duration(seconds: 2);
            final event = notificationEventFromSse(raw);
            if (event != null && !closed) controller.add(event);
          }
        } on Object {
          // Retried below.
        }
        if (closed) break;
        await Future<void>.delayed(backoff);
        backoff = Duration(
          milliseconds: min(backoff.inMilliseconds * 2, 30000),
        );
      }
    }

    controller = StreamController<NotificationEvent>(
      onListen: () => unawaited(run()),
      onCancel: () {
        closed = true;
        cancel?.cancel();
      },
    );
    return controller.stream;
  };
});
