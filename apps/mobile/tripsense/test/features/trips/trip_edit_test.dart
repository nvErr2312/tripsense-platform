import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/trips/data/trips_repository_impl.dart';
import 'package:trip/features/trips/domain/trips.dart';

import '../../support/fake_http_adapter.dart';

void main() {
  test('editing a trip sends every field and can clear the notes', () async {
    final adapter = FakeHttpAdapter((_) => (200, {'data': <String, Object>{}}));
    final repo = TripsRepositoryImpl(dioWith(adapter));

    await repo.updateDetails(
      't1',
      const NewTrip(
        name: ' Hue ',
        destinationName: 'Hue',
        startDate: '2026-12-24',
        endDate: '2026-12-26',
        budgetAmount: 500000,
        notes: '',
      ),
    );

    final request = adapter.requests.single;
    expect(request.method, 'PATCH');
    expect(request.path, '/api/trips/t1');
    final body = request.data as Map;
    expect(body['name'], 'Hue');
    expect(body['endDate'], '2026-12-26');
    expect(body['budgetAmount'], 500000);
    expect(body['notes'], '');
    expect(body.containsKey('travelerCount'), isFalse);
  });

  test('editing an item sends its version and can clear the times', () async {
    final adapter = FakeHttpAdapter((_) => (200, {'data': <String, Object>{}}));
    final repo = TripsRepositoryImpl(dioWith(adapter));

    await repo.updateItem(
      't1',
      const ItineraryItem(id: 'i1', dayId: 'd1', title: 'Old', version: 3),
      const NewItineraryItem(title: 'New', type: ItineraryItemType.meal),
    );

    final request = adapter.requests.single;
    expect(request.path, '/api/trips/t1/itinerary/items/i1');
    final body = request.data as Map;
    expect(body['title'], 'New');
    expect(body['type'], 'MEAL');
    expect(body['version'], 3);
    expect(body['clearTimes'], isTrue);
  });
}
