import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';

/// Connects this install to push notifications. Every method is safe to call
/// without Firebase configuration, where it does nothing.
abstract interface class PushRegistrar {
  /// Asks for permission, registers the device token for the signed-in user
  /// and reports notification taps through [onOpen].
  Future<void> register({
    required String locale,
    required void Function(Map<String, dynamic> data) onOpen,
  });

  /// Stops pushes to this device for the account that is signing out.
  Future<void> unregister();
}

final pushRegistrarProvider = Provider<PushRegistrar>(
  (ref) => FirebasePushRegistrar(() => ref.read(gatewayClientProvider)),
);

class FirebasePushRegistrar implements PushRegistrar {
  FirebasePushRegistrar(this._dio);

  final Dio Function() _dio;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _openSubscription;
  String? _token;

  bool get _available {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return mobile && Firebase.apps.isNotEmpty;
  }

  @override
  Future<void> register({
    required String locale,
    required void Function(Map<String, dynamic> data) onOpen,
  }) async {
    if (!_available) return;
    final messaging = FirebaseMessaging.instance;
    try {
      await _cancel();
      _openSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => onOpen(message.data),
      );
      // Set only when a tap on a push launched the app from a closed state.
      final launchedBy = await messaging.getInitialMessage();
      if (launchedBy != null) onOpen(launchedBy.data);

      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // iOS hands out an FCM token only after APNs has answered.
      if (defaultTargetPlatform == TargetPlatform.iOS &&
          await messaging.getAPNSToken() == null) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (await messaging.getAPNSToken() == null) return;
      }
      _tokenSubscription = messaging.onTokenRefresh.listen(
        (token) => unawaited(_send(token, locale)),
      );
      final token = await messaging.getToken();
      if (token != null) await _send(token, locale);
    } on Object catch (error) {
      debugPrint('Push registration skipped: ${error.runtimeType}');
    }
  }

  Future<void> _send(String token, String locale) async {
    try {
      await _dio().put<Object?>(
        '/api/social/devices',
        data: {
          'token': token,
          'platform': defaultTargetPlatform == TargetPlatform.iOS
              ? 'IOS'
              : 'ANDROID',
          'locale': locale,
        },
      );
      _token = token;
    } on Object catch (error) {
      debugPrint('Push token not registered: ${error.runtimeType}');
    }
  }

  @override
  Future<void> unregister() async {
    if (!_available) return;
    await _cancel();
    final token = _token;
    _token = null;
    try {
      if (token != null) {
        await _dio()
            .delete<Object?>('/api/social/devices', data: {'token': token})
            .timeout(const Duration(seconds: 5));
      }
    } on Object catch (error) {
      debugPrint('Push token not released: ${error.runtimeType}');
    }
    try {
      // Invalidates the token even when the request above did not get through.
      await FirebaseMessaging.instance.deleteToken().timeout(
        const Duration(seconds: 5),
      );
    } on Object catch (error) {
      debugPrint('Push token not deleted: ${error.runtimeType}');
    }
  }

  Future<void> _cancel() async {
    await _tokenSubscription?.cancel();
    await _openSubscription?.cancel();
    _tokenSubscription = null;
    _openSubscription = null;
  }
}
