import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/collections/domain/collections.dart';
import 'package:trip/features/places/domain/place.dart';
import 'package:trip/features/places/domain/place_tools.dart';

SavedPlaceItem _saved(String name, {String? address}) => SavedPlaceItem(
  placeRef: name,
  place: Place(id: name, name: name, address: address),
);

void main() {
  test('directionsUri prefers coordinates and adds the origin', () {
    final uri = directionsUri(
      const Place(id: 'p', name: 'Hoi An', location: GeoPoint(15.88, 108.33)),
      from: const GeoPoint(16.0, 108.2),
    )!;
    expect(uri.host, 'www.google.com');
    expect(uri.queryParameters['destination'], '15.88,108.33');
    expect(uri.queryParameters['origin'], '16.0,108.2');
  });

  test('directionsUri falls back to the name, or null without data', () {
    expect(
      directionsUri(
        const Place(id: 'p', name: 'Cafe A'),
      )!.queryParameters['destination'],
      'Cafe A',
    );
    expect(directionsUri(const Place(id: 'p', name: ' ')), isNull);
  });

  test('distance and formatting', () {
    final d = distanceMeters(
      const GeoPoint(16.0, 108.0),
      const GeoPoint(16.0, 108.01),
    );
    expect(d, closeTo(1070, 20));
    expect(formatDistance(850), '850 m');
    expect(formatDistance(2400), '2.4 km');
    expect(formatDistance(15000), '15 km');
  });

  test('filterSaved ignores case and diacritics', () {
    final items = [
      _saved('Bãi biển Mỹ Khê', address: 'Sơn Trà'),
      _saved('Cafe A'),
    ];
    expect(filterSaved(items, 'my khe').single.placeRef, 'Bãi biển Mỹ Khê');
    expect(filterSaved(items, 'SON TRA'), hasLength(1));
    expect(filterSaved(items, ''), hasLength(2));
    expect(filterSaved(items, 'zzz'), isEmpty);
  });

  test('nextFeedLimit grows and caps', () {
    expect(nextFeedLimit(20), 40);
    expect(nextFeedLimit(90), 100);
  });
}
