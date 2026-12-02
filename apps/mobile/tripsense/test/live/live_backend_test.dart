// Runs the real repositories against a running backend. Skipped unless
// LIVE_API is set, e.g.
//   flutter test test/live --dart-define=LIVE_API=http://localhost:18080 \
//     --dart-define=LIVE_USER_A=a@x.com --dart-define=LIVE_USER_B=b@x.com \
//     --dart-define=LIVE_PASSWORD=...
// Needs two activated accounts with display names set.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/core/network/uuid.dart';
import 'package:trip/features/chat/data/chat_repository_impl.dart';
import 'package:trip/features/chat/domain/chat.dart';
import 'package:trip/features/notifications/data/notifications_repository_impl.dart';
import 'package:trip/features/planner/data/planner_repository_impl.dart';
import 'package:trip/features/planner/domain/planner.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';

const _api = String.fromEnvironment('LIVE_API');
const _userA = String.fromEnvironment('LIVE_USER_A');
const _userB = String.fromEnvironment('LIVE_USER_B');
const _password = String.fromEnvironment('LIVE_PASSWORD');

Future<Dio> _login(String email) async {
  final dio = Dio(
    BaseOptions(
      baseUrl: _api,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 90),
    ),
  );
  final response = await dio.post<Map<String, dynamic>>(
    '/api/auth/login',
    data: {'email': email, 'password': _password},
  );
  final token = (response.data!['data'] as Map)['accessToken'] as String;
  dio.options.headers['Authorization'] = 'Bearer $token';
  return dio;
}

void main() {
  final live = _api.isNotEmpty;
  late Dio a;
  late Dio b;

  setUpAll(() async {
    if (!live) return;
    a = await _login(_userA);
    b = await _login(_userB);
  });

  group('live chat', () {
    test('request, accept and reply between two users', () async {
      final chatA = ChatRepositoryImpl(a);
      final chatB = ChatRepositoryImpl(b);

      final peers = await chatA.searchUsers('QA');
      expect(peers.isNotEmpty, isTrue, reason: 'user search finds QA users');
      final bob = peers.firstWhere((p) => p.displayName.contains('Bob'));

      var conversation = await chatA.open(bob.userId);
      final text = 'live ${DateTime.now().millisecondsSinceEpoch}';
      // A second message to a pending request is rejected (409): fine.
      try {
        final sent = await chatA.send(
          conversation.id,
          clientMessageId: newUuid(),
          text: text,
        );
        expect(sent.text, text);
      } on AppFailure catch (e) {
        expect(e.type, AppFailureType.conflict);
      }

      final inboxB = await chatB.conversations();
      final theirs = inboxB.items.firstWhere((c) => c.id == conversation.id);
      expect(theirs.lastMessage, isNotNull);
      expect((await chatB.unreadSummary()).messages, greaterThan(0));

      if (theirs.state != ConversationState.active) {
        conversation = await chatB.accept(conversation.id);
        expect(conversation.state, ConversationState.active);
      }
      final reply = await chatB.send(
        conversation.id,
        clientMessageId: newUuid(),
        text: 'reply $text',
      );
      final thread = await chatA.messages(conversation.id);
      expect(thread.items.any((m) => m.id == reply.id), isTrue);
      await chatA.markRead(conversation.id, thread.items.last.seq);
    });
  }, skip: !live);

  group('live notifications and calendar', () {
    test('notifications load from every source', () async {
      final repo = NotificationsRepositoryImpl(
        dio: a,
        trips: TripsRepositoryImpl(a),
        chat: ChatRepositoryImpl(a),
      );
      final items = await repo.load();
      expect(items, isA<List<Object?>>());
    });

    test('trips page used by the calendar loads', () async {
      final page = await TripsRepositoryImpl(a).list(size: 50);
      expect(page.items, isA<List<Object?>>());
    });
  }, skip: !live);

  group('live planner', () {
    test(
      'models list and a streamed answer',
      timeout: const Timeout(Duration(minutes: 3)),
      () async {
        final repo = PlannerRepositoryImpl(a);
        final models = await repo.models();
        expect(models.models.any((m) => m.id == 'gpt-4o-mini'), isTrue);

        final chatId = newUuid();
        final events = await repo
            .send(
              chatId: chatId,
              messageId: newUuid(),
              text: 'Say hello in one short sentence.',
              modelId: 'gpt-4o-mini',
            )
            .toList();
        expect(events.any((e) => e is StreamFailed), isFalse);
        final text = events.whereType<TextDelta>().map((e) => e.text).join();
        expect(text.trim(), isNotEmpty);

        final chats = await repo.chats();
        expect(chats.any((c) => c.id == chatId), isTrue);
        final history = await repo.history(chatId);
        expect(history.first.role, PlannerRole.user);
        expect(history.last.role, PlannerRole.assistant);
        expect(history.last.text, isNotEmpty);

        await repo.deleteChat(chatId);
        expect((await repo.chats()).any((c) => c.id == chatId), isFalse);
      },
    );
  }, skip: !live);
}
