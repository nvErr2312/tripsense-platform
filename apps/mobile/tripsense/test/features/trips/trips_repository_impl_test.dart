import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/errors/app_failure.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/features/trips/domain/trips.dart';

import '../../support/fake_http_adapter.dart';

const _uuid = '123e4567-e89b-12d3-a456-426614174000';

void main() {
  late FakeHttpAdapter adapter;
  late TripsRepositoryImpl repo;
  var status = 200;

  setUp(() {
    status = 200;
    adapter = FakeHttpAdapter((o) {
      if (status != 200) return (status, {'success': false});
      final key = '${o.method} ${o.path}';
      return switch (key) {
        'GET /api/trips' => (
          200,
          {
            'data': {
              'content': [
                {
                  'id': 't1',
                  'name': 'Hue',
                  'destinationName': 'Hue',
                  'startDate': '2026-12-24',
                  'endDate': '2026-12-26',
                  'status': 'CONFIRMED',
                  'displayStatus': 'UPCOMING',
                  'version': 1,
                  'aggregateRevision': 7,
                },
              ],
              'page': 0,
              'totalPages': 3,
            },
          },
        ),
        'GET /api/trips/t1/itinerary' => (
          200,
          {
            'data': {
              'tripId': 't1',
              'revision': 7,
              'capabilities': {'canEdit': true, 'canManageMembers': false},
              'days': [
                {
                  'id': 'd1',
                  'date': '2026-12-24',
                  'dayNumber': 1,
                  'items': [
                    {
                      'id': 'i1',
                      'dayId': 'd1',
                      'type': 'MEAL',
                      'title': 'Bun bo',
                      'startTime': '07:00:00',
                      'status': 'PLANNED',
                      'version': 4,
                    },
                  ],
                },
              ],
            },
          },
        ),
        'GET /api/trips/t1/collaboration' => (
          200,
          {
            'data': {
              'currentUserRole': 'NON_MEMBER',
              'members': [
                {'id': 'm1', 'userId': 'u1', 'role': 'OWNER'},
              ],
              'pendingInvitations': [
                {
                  'id': 'inv1',
                  'tripId': 't1',
                  'tripName': 'Hue',
                  'inviteeEmail': 'a@b.c',
                  'role': 'VIEWER',
                  'status': 'PENDING',
                },
              ],
            },
          },
        ),
        'POST /api/trips/t1/itinerary/days/d1/items' => (
          200,
          {
            'data': {'id': 'i9', 'dayId': 'd1', 'title': 'x'},
          },
        ),
        _ => (200, {'success': true, 'data': <String, Object?>{}}),
      };
    });
    repo = TripsRepositoryImpl(dioWith(adapter));
  });

  test('list parses trips, revision and paging', () async {
    final page = await repo.list(page: 1, status: 'CONFIRMED');
    final request = adapter.requests.single;
    expect(request.queryParameters, {
      'page': 1,
      'size': 20,
      'status': 'CONFIRMED',
    });
    final trip = page.items.single;
    expect(trip.displayStatus, TripDisplayStatus.upcoming);
    expect(trip.revision, 7);
    expect(trip.dayCount, 3);
    expect(page.hasMore, isTrue);
  });

  test('create sends only the filled fields', () async {
    await repo.create(
      const NewTrip(
        name: ' Trip ',
        destinationName: 'Da Nang',
        startDate: '2026-12-24',
        endDate: '2026-12-25',
        notes: '  ',
      ),
    );
    expect(adapter.requests.single.data, {
      'name': 'Trip',
      'destinationName': 'Da Nang',
      'startDate': '2026-12-24',
      'endDate': '2026-12-25',
    });
  });

  test('itinerary maps days, items and capabilities', () async {
    final itinerary = await repo.itinerary('t1');
    expect(itinerary.revision, 7);
    expect(itinerary.canEdit, isTrue);
    expect(itinerary.canManageMembers, isFalse);
    final item = itinerary.days.single.items.single;
    expect(item.type, ItineraryItemType.meal);
    expect(item.version, 4);
  });

  test('addItem sends placeId only for UUID refs', () async {
    await repo.addItem(
      't1',
      'd1',
      const NewItineraryItem(title: 'Beach', placeRef: _uuid),
      expectedTripRevision: 7,
    );
    var body = adapter.requests.last.data as Map;
    expect(body['placeId'], _uuid);
    expect(body['placeRef'], _uuid);
    expect(body['expectedTripRevision'], 7);

    await repo.addItem(
      't1',
      'd1',
      const NewItineraryItem(title: 'Cafe', placeRef: 'osm:42'),
    );
    body = adapter.requests.last.data as Map;
    expect(body.containsKey('placeId'), isFalse);
    expect(body['placeRef'], 'osm:42');
  });

  test('setItemStatus and deleteItem send the optimistic versions', () async {
    const item = ItineraryItem(id: 'i1', dayId: 'd1', title: 'x', version: 4);
    await repo.setItemStatus('t1', item, ItineraryItemStatus.done);
    expect(adapter.requests.last.data, {'status': 'DONE', 'version': 4});

    await repo.deleteItem('t1', item, revision: 7);
    expect(adapter.requests.last.method, 'DELETE');
    expect(adapter.requests.last.queryParameters, {
      'expectedTripRevision': 7,
      'expectedItemVersion': 4,
    });
  });

  test('collaboration treats NON_MEMBER as no role', () async {
    final collab = await repo.collaboration('t1');
    expect(collab.currentUserRole, isNull);
    expect(collab.members.single.role, TripMemberRole.owner);
    expect(collab.pendingInvitations.single.role, TripMemberRole.viewer);
  });

  test('invitation endpoints use the right verbs and paths', () async {
    await repo.invite('t1', email: ' a@b.c ', role: TripMemberRole.editor);
    expect(adapter.requests.last.path, '/api/trips/t1/invitations');
    expect(adapter.requests.last.data, {'email': 'a@b.c', 'role': 'EDITOR'});

    await repo.respondInvitation('inv1', accept: false);
    expect(adapter.requests.last.path, '/api/trips/invitations/inv1/decline');

    await repo.respondInvitationByToken('tok', accept: true);
    expect(
      adapter.requests.last.path,
      '/api/trips/invitations/token/tok/accept',
    );

    await repo.changeRole('t1', 'm2', TripMemberRole.viewer);
    expect(adapter.requests.last.method, 'PATCH');
    await repo.removeMember('t1', 'm2');
    expect(adapter.requests.last.method, 'DELETE');
    await repo.leave('t1');
    expect(adapter.requests.last.path, '/api/trips/t1/leave');
  });

  test('server errors become AppFailure', () async {
    status = 403;
    await expectLater(
      repo.get('t1'),
      throwsA(
        isA<AppFailure>().having(
          (f) => f.type,
          'type',
          AppFailureType.forbidden,
        ),
      ),
    );
  });
}
