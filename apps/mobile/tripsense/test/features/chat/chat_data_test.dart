import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/network/sse.dart';
import 'package:trip/core/network/uuid.dart';
import 'package:trip/features/chat/data/chat_repository_impl.dart';
import 'package:trip/features/chat/domain/chat.dart';

import '../../support/fake_http_adapter.dart';

const _message = {
  'id': 'm1',
  'clientMessageId': 'c1',
  'conversationId': 'conv1',
  'seq': '2',
  'senderId': 'u1',
  'type': 'TEXT',
  'text': 'Xin chao Bob',
  'sharedTrip': null,
  'offer': null,
  'createdAt': '2026-11-24T12:21:53.599613Z',
  'status': 'sent',
};

Map<String, Object?> _conversation({String state = 'PENDING'}) => {
  'id': 'conv1',
  'peer': {'userId': 'u2', 'displayName': 'QA Bob', 'avatarUrl': null},
  'state': state,
  'requestDirection': 'INCOMING',
  'lastMessage': _message,
  'unreadCount': 1,
  'muted': false,
  'updatedAt': '2026-11-24T12:21:53.599613Z',
  'online': false,
};

void main() {
  late FakeHttpAdapter adapter;
  late ChatRepositoryImpl repo;

  setUp(() {
    adapter = FakeHttpAdapter((o) {
      final key = '${o.method} ${o.path}';
      return switch (key) {
        'GET /api/social/chat/conversations' => (
          200,
          {
            'data': {
              'items': [_conversation()],
              'nextCursor': 'next-1',
            },
          },
        ),
        'GET /api/social/chat/conversations/conv1/messages' => (
          200,
          {
            'data': {
              'items': [
                {..._message, 'seq': '5', 'id': 'm5'},
                {..._message, 'seq': '3', 'id': 'm3'},
                {..._message, 'seq': '10', 'id': 'm10'},
              ],
              'nextCursor': null,
            },
          },
        ),
        'GET /api/social/chat/users' => (
          200,
          {
            'data': [
              {'userId': 'u2', 'displayName': 'QA Bob', 'avatarUrl': null},
            ],
          },
        ),
        'POST /api/social/chat/conversations' => (
          200,
          {'data': _conversation(state: 'DRAFT')},
        ),
        'POST /api/social/chat/conversations/conv1/messages' => (
          200,
          {'data': _message},
        ),
        'GET /api/social/chat/unread-summary' => (
          200,
          {
            'data': {'unreadConversationsCount': 2, 'totalUnreadMessages': 7},
          },
        ),
        'PUT /api/social/chat/conversations/conv1/read' => (
          200,
          <String, Object?>{'data': {}},
        ),
        _ => (404, {'message': 'nope'}),
      };
    });
    repo = ChatRepositoryImpl(dioWith(adapter));
  });

  test(
    'conversations parse state, direction, last message and cursor',
    () async {
      final page = await repo.conversations();
      final c = page.items.single;
      expect(c.state, ConversationState.pending);
      expect(c.requestDirection, RequestDirection.incoming);
      expect(c.isIncomingRequest, isTrue);
      expect(c.peer.displayName, 'QA Bob');
      expect(c.lastMessage?.text, 'Xin chao Bob');
      expect(c.unreadCount, 1);
      expect(page.nextCursor, 'next-1');
      expect(page.hasMore, isTrue);
    },
  );

  test('messages are returned oldest first by numeric sequence', () async {
    final page = await repo.messages('conv1');
    expect([for (final m in page.items) m.seqNumber], [3, 5, 10]);
    expect(page.nextCursor, isNull);
  });

  test('search skips the call for short queries', () async {
    expect(await repo.searchUsers('a'), isEmpty);
    expect(adapter.requests, isEmpty);
    final people = await repo.searchUsers('QA');
    expect(people.single.userId, 'u2');
  });

  test('send posts a TEXT message with the client id', () async {
    final sent = await repo.send(
      'conv1',
      clientMessageId: 'c1',
      text: 'Xin chao Bob',
    );
    final body = adapter.requests.single.data as Map;
    expect(body['clientMessageId'], 'c1');
    expect(body['type'], 'TEXT');
    expect(sent.id, 'm1');
  });

  test('unread summary and mark read', () async {
    final summary = await repo.unreadSummary();
    expect(summary.conversations, 2);
    expect(summary.messages, 7);
    await repo.markRead('conv1', '5');
    expect((adapter.requests.last.data as Map)['throughSeq'], '5');
  });

  test('open returns a draft conversation', () async {
    final c = await repo.open('u2');
    expect(c.state, ConversationState.draft);
    expect((adapter.requests.single.data as Map)['recipientId'], 'u2');
  });

  group('sse', () {
    test('parses named events and skips comments', () async {
      final events = await parseSse(
        Stream.value(
          utf8.encode(
            ':heartbeat\n\nevent: chat.changed\ndata: {"a":1}\n\n'
            'data: plain\n\n',
          ),
        ),
      ).toList();
      expect(events.map((e) => e.event), ['chat.changed', 'message']);
      expect(events.first.data, '{"a":1}');
      expect(events.last.data, 'plain');
    });

    test('joins multi-line data and handles split chunks', () async {
      final events = await parseSse(
        Stream.fromIterable([
          utf8.encode('event: x\ndata: one\nda'),
          utf8.encode('ta: two\n\n'),
        ]),
      ).toList();
      expect(events.single.data, 'one\ntwo');
    });
  });

  test('newUuid produces distinct RFC 4122 v4 ids', () {
    final a = newUuid();
    final b = newUuid();
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(a, matches(pattern));
    expect(a, isNot(b));
  });
}
