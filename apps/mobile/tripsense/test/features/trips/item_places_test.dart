import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/live_location/domain/trip_pins.dart';
import 'package:trip/features/places/domain/place.dart';
import 'package:trip/features/trips/domain/item_places.dart';
import 'package:trip/features/trips/domain/trips.dart';

import '../../support/fake_places_repository.dart';

void main() {
  test('a destination matches with or without accents', () {
    expect(presetFor('Da Nang')?.id, 'danang');
    expect(presetFor('Đà Nẵng, Việt Nam')?.id, 'danang');
    expect(presetFor('Tokyo'), isNull);
  });

  test('a hit far from the destination is rejected', () {
    final near = samplePlace('a', location: const GeoPoint(16.06, 108.22));
    final far = samplePlace('b', location: const GeoPoint(21.03, 105.85));
    expect(isInDestination(near, 'Da Nang'), isTrue);
    expect(isInDestination(far, 'Da Nang'), isFalse);
  });

  test('moves and notes are not looked up', () {
    expect(hasPlace(ItineraryItemType.place), isTrue);
    expect(hasPlace(ItineraryItemType.transfer), isFalse);
    expect(hasPlace(ItineraryItemType.flight), isFalse);
    expect(hasPlace(ItineraryItemType.note), isFalse);
  });

  test('places are numbered from 1 within their day, skipping moves', () {
    const items = [
      ItineraryItem(id: 'a', dayId: 'd', title: 'A'),
      ItineraryItem(
        id: 'taxi',
        dayId: 'd',
        title: 'Taxi',
        type: ItineraryItemType.transfer,
      ),
      ItineraryItem(id: 'b', dayId: 'd', title: 'B'),
    ];
    expect(placeNumbers(items), {'a': 1, 'b': 2});
  });

  test('the map starts on today during the trip, otherwise on every day', () {
    const itinerary = Itinerary(
      tripId: 't1',
      revision: 1,
      canEdit: false,
      canManageMembers: false,
      days: [
        ItineraryDay(id: 'd1', date: '2026-12-24', dayNumber: 1, items: []),
        ItineraryDay(id: 'd2', date: '2026-12-25', dayNumber: 2, items: []),
      ],
    );
    expect(defaultDayChoice(itinerary, DateTime(2026, 12, 25, 9)), 'd2');
    expect(defaultDayChoice(itinerary, DateTime(2026, 12, 1)), allDays);
    expect(chosenDays(itinerary, allDays), hasLength(2));
    expect(chosenDays(itinerary, 'd1').single.dayNumber, 1);
    expect(chosenDays(itinerary, noDays), isEmpty);
  });
}
