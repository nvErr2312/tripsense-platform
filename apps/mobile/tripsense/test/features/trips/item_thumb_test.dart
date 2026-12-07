import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/places/data/places_repository_impl.dart';
import 'package:trip/features/places/domain/place.dart';
import 'package:trip/features/trips/domain/trips.dart';
import 'package:trip/features/trips/presentation/item_thumb.dart';

import '../../support/fake_places_repository.dart';
import '../../support/fake_trips_repository.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakePlacesRepository places, {
    ItineraryItem item = sampleItem,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [placesRepositoryProvider.overrideWithValue(places)],
        child: MaterialApp(
          home: ItemThumb(
            item: item,
            destination: 'Da Nang',
            fallback: const Icon(Icons.place),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows the photo of the place found', (tester) async {
    final places = FakePlacesRepository()
      ..searchResult = const [
        Place(
          id: 'p',
          name: 'My Khe',
          location: GeoPoint(16.06, 108.24),
          photoUrls: ['https://example.com/a.jpg'],
        ),
      ];
    await pump(tester, places);
    expect(find.byType(CachedNetworkImage), findsOneWidget);
  });

  testWidgets('keeps the icon when the lookup fails', (tester) async {
    final places = FakePlacesRepository()..searchError = StateError('offline');
    await pump(tester, places);
    expect(find.byIcon(Icons.place), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('uses the saved copy of a known place without searching', (
    tester,
  ) async {
    final places = FakePlacesRepository()
      ..snapshotsResult = const [
        Place(
          id: 'p',
          name: 'My Khe',
          photoUrls: ['https://res.cloudinary.com/a.jpg'],
        ),
      ];
    await pump(
      tester,
      places,
      item: const ItineraryItem(
        id: 'i2',
        dayId: 'd1',
        title: 'My Khe',
        placeRef: 'p',
      ),
    );
    expect(find.byType(CachedNetworkImage), findsOneWidget);
    expect(places.snapshotCalls, [
      ['p'],
    ]);
    expect(places.searchCalls, isEmpty);
  });
}
