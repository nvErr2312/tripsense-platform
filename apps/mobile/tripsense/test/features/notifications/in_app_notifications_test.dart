import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip/app/app_router.dart';
import 'package:trip/app/app_theme.dart';
import 'package:trip/app/routes.dart';
import 'package:trip/core/network/gateway_client.dart';
import 'package:trip/core/network/sse.dart';
import 'package:trip/features/chat/data/chat_repository_impl.dart';
import 'package:trip/features/collections/presentation/collections_controller.dart';
import 'package:trip/features/notifications/data/notification_events.dart';
import 'package:trip/features/notifications/data/notifications_repository_impl.dart';
import 'package:trip/features/notifications/data/push_registrar.dart';
import 'package:trip/features/notifications/domain/notifications.dart';
import 'package:trip/features/notifications/presentation/notification_host.dart';
import 'package:trip/features/notifications/presentation/notification_presenter.dart';
import 'package:trip/features/notifications/presentation/notification_settings_screen.dart';
import 'package:trip/l10n/gen/app_localizations.dart';

import '../../support/fake_chat_repository.dart';
import '../../support/fake_http_adapter.dart';
import '../../support/fake_trips_repository.dart';

const _id = '11111111-2222-3333-4444-555555555555';

class _FakePush implements PushRegistrar {
  int registered = 0;
  void Function(Map<String, dynamic>)? onOpen;

  @override
  Future<void> register({
    required String locale,
    required void Function(Map<String, dynamic> data) onOpen,
  }) async {
    registered++;
    this.onOpen = onOpen;
  }

  @override
  Future<void> unregister() async {}
}

NotificationEvent _event(
  String type, {
  String category = 'COMMUNITY',
  String kind = 'POST',
  bool silent = false,
  Map<String, String> params = const {},
}) => NotificationEvent(
  silent: silent,
  notification: activityNotificationFromJson({
    'id': _id,
    'type': type,
    'category': category,
    'actor': {'displayName': 'Linh'},
    'actorCount': 1,
    'target': {'kind': kind, 'id': _id},
    'params': params,
    'createdAt': '2026-12-17T08:30:00Z',
  }),
);

void main() {
  group('parsing', () {
    test('reads an event from the stream', () {
      final event = notificationEventFromSse(
        SseEvent(
          event: 'notification.created',
          data: jsonEncode({
            'silent': false,
            'notification': {
              'id': _id,
              'type': 'POST_LIKED',
              'category': 'COMMUNITY',
              'actorCount': 4,
              'actor': {'id': _id, 'displayName': 'Linh'},
              'target': {'kind': 'POST', 'id': _id},
              'params': <String, String>{},
            },
          }),
        ),
      );
      expect(event!.notification.eventType, 'POST_LIKED');
      expect(event.notification.actorCount, 4);
      expect(event.notification.read, isFalse);
    });

    test('ignores heartbeats and unreadable payloads', () {
      expect(
        notificationEventFromSse(
          const SseEvent(event: 'notification.heartbeat', data: '{}'),
        ),
        isNull,
      );
      expect(
        notificationEventFromSse(
          const SseEvent(event: 'notification.created', data: 'nope'),
        ),
        isNull,
      );
    });
  });

  group('destinations', () {
    String go(String kind, {String? id = _id, String? type}) =>
        notificationLocation(type: type, targetKind: kind, targetId: id);

    test('each target opens its own screen', () {
      expect(go('CONVERSATION'), Routes.chatThread(_id));
      expect(go('POST'), Routes.communityPost(_id));
      expect(go('USER'), Routes.communityUser(_id));
      expect(go('TRIP'), Routes.trip(_id));
      expect(go('TRIP', type: 'TRIP_EXPENSE_ADDED'), Routes.tripBudget(_id));
      expect(go('HOTEL_BOOKING', id: null), Routes.reservations);
      expect(go('INVITATION'), Routes.notifications);
    });

    test('an id that is not a UUID never becomes part of a path', () {
      expect(go('POST', id: '../../settings'), Routes.notifications);
      expect(go('CONVERSATION', id: 'https://evil.example'), Routes.chat);
    });
  });

  group('repository', () {
    test('loads activity and partner booking updates', () async {
      final repo = NotificationsRepositoryImpl(
        dio: dioWith(
          FakeHttpAdapter(
            (o) => switch (o.path) {
              '/api/social/notifications' => (
                200,
                {
                  'data': {
                    'items': [
                      {'id': 'a1', 'type': 'POST_LIKED', 'category': 'COMMUNITY'},
                    ],
                  },
                },
              ),
              '/api/partners/notifications' => (
                200,
                {
                  'data': [
                    {'id': 'p1', 'message': 'Table confirmed'},
                  ],
                },
              ),
              _ => (200, <String, Object?>{'data': <Object?>[]}),
            },
          ),
        ),
        trips: FakeTripsRepository(),
        chat: FakeChatRepository(),
      );
      final items = await repo.load();
      expect({for (final n in items) n.id}, {'activity-a1', 'partner-p1'});
    });

    test('marks each kind read on the service that owns it', () async {
      final paths = <String>[];
      final repo = NotificationsRepositoryImpl(
        dio: dioWith(
          FakeHttpAdapter((o) {
            paths.add(o.path);
            return (200, <String, Object?>{});
          }),
        ),
        trips: FakeTripsRepository(),
        chat: FakeChatRepository(),
      );
      for (final (kind, id) in [
        (NotificationKind.activity, 'activity-a1'),
        (NotificationKind.hotel, 'hotel-h1'),
        (NotificationKind.partner, 'partner-p1'),
        (NotificationKind.chat, 'chat-summary'),
      ]) {
        await repo.markRead(AppNotification(id: id, kind: kind, read: false));
      }
      expect(paths, [
        '/api/social/notifications/a1/read',
        '/api/hotels/notifications/h1/read',
        '/api/partners/notifications/p1/read',
      ]);
    });
  });

  group('banner', () {
    late StreamController<NotificationEvent> events;
    late _FakePush push;
    late GoRouter router;

    Future<void> pump(
      WidgetTester tester, {
      String? userId = 'u1',
      String initial = '/',
    }) async {
      events = StreamController<NotificationEvent>.broadcast();
      push = _FakePush();
      Widget page(String name) => Scaffold(body: Center(child: Text(name)));
      router = GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(path: '/', builder: (_, _) => page('HOME')),
          GoRoute(
            path: Routes.communityPostPattern,
            builder: (_, _) => page('POST PAGE'),
          ),
          GoRoute(
            path: Routes.chatThreadPattern,
            builder: (_, _) => page('THREAD'),
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(events.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            signedInUserIdProvider.overrideWithValue(userId),
            pushRegistrarProvider.overrideWithValue(push),
            notificationStreamProvider.overrideWithValue((_) => events.stream),
            chatRepositoryProvider.overrideWithValue(FakeChatRepository()),
            gatewayClientProvider.overrideWithValue(
              dioWith(
                FakeHttpAdapter(
                  (_) => (200, <String, Object?>{'data': <String, Object?>{}}),
                ),
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildTripSenseTheme(),
            builder: (_, child) => NotificationHost(child: child!),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> emit(WidgetTester tester, NotificationEvent event) async {
      events.add(event);
      await tester.pump();
      await tester.pumpAndSettle();
    }

    final banner = find.byKey(const Key('in-app-banner'));

    testWidgets('appears for a new event and leaves on its own', (tester) async {
      await pump(tester);
      await emit(tester, _event('POST_LIKED'));
      expect(banner, findsOneWidget);
      expect(find.text('Linh liked your post'), findsOneWidget);
      await tester.pump(NotificationHost.bannerDuration);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });

    testWidgets('a tap opens what the notification is about', (tester) async {
      await pump(tester);
      await emit(tester, _event('POST_COMMENTED'));
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(find.text('POST PAGE'), findsOneWidget);
      expect(banner, findsNothing);
    });

    testWidgets('the close button dismisses it', (tester) async {
      await pump(tester);
      await emit(tester, _event('POST_LIKED'));
      await tester.tap(find.byKey(const Key('in-app-banner-dismiss')));
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
    });

    testWidgets('a group that is switched off shows nothing', (tester) async {
      await pump(tester);
      await emit(tester, _event('POST_LIKED', silent: true));
      expect(banner, findsNothing);
    });

    testWidgets('a message shows its sender and preview', (tester) async {
      await pump(tester);
      await emit(
        tester,
        _event(
          'CHAT_MESSAGE',
          category: 'MESSAGES',
          kind: 'CONVERSATION',
          params: {'preview': 'See you at 7'},
        ),
      );
      expect(find.text('Linh'), findsOneWidget);
      expect(find.text('See you at 7'), findsOneWidget);
      await tester.pump(NotificationHost.bannerDuration);
    });

    testWidgets('no banner for the conversation that is open', (tester) async {
      await pump(tester, initial: Routes.chatThread(_id));
      await emit(
        tester,
        _event('CHAT_MESSAGE', category: 'MESSAGES', kind: 'CONVERSATION'),
      );
      expect(banner, findsNothing);
    });

    testWidgets('does not listen or ask for push while signed out', (
      tester,
    ) async {
      await pump(tester, userId: null);
      expect(events.hasListener, isFalse);
      expect(push.registered, 0);
    });

    testWidgets('a tapped push opens its target', (tester) async {
      await pump(tester);
      expect(push.registered, 1);
      push.onOpen!({'type': 'POST_LIKED', 'targetKind': 'POST', 'targetId': _id});
      await tester.pumpAndSettle();
      expect(find.text('POST PAGE'), findsOneWidget);
    });

    testWidgets('closes the stream when the app leaves the screen', (
      tester,
    ) async {
      await pump(tester);
      expect(events.hasListener, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(events.hasListener, isFalse);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(events.hasListener, isTrue);
    });
  });

  group('settings screen', () {
    Future<List<Object?>> pump(WidgetTester tester, {int saveStatus = 200}) async {
      final saved = <Object?>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            gatewayClientProvider.overrideWithValue(
              dioWith(
                FakeHttpAdapter((o) {
                  if (o.method == 'PUT') {
                    saved.add(o.data);
                    return (saveStatus, <String, Object?>{});
                  }
                  return (
                    200,
                    {
                      'data': {
                        'messages': true,
                        'community': false,
                        'trips': true,
                        'bookings': true,
                      },
                    },
                  );
                }),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTripSenseTheme(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            locale: const Locale('en'),
            home: const NotificationSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('turning a group off saves all four values', (tester) async {
      final saved = await pump(tester);
      await tester.tap(find.byKey(const Key('notif-pref-trips')));
      await tester.pumpAndSettle();
      expect(saved.single, {
        'messages': true,
        'community': false,
        'trips': false,
        'bookings': true,
      });
    });

    testWidgets('a failed save says so', (tester) async {
      await pump(tester, saveStatus: 500);
      await tester.tap(find.byKey(const Key('notif-pref-trips')));
      await tester.pumpAndSettle();
      expect(find.text('Could not save the setting. Try again.'), findsOneWidget);
    });
  });
}
