import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/features/places/data/places_repository_impl.dart';

import '../../support/fake_http_adapter.dart';

void main() {
  test('saved places are asked for with a JSON list of ids', () async {
    final adapter = FakeHttpAdapter((_) => (200, {'data': <Object>[]}));
    await PlacesRepositoryImpl(dioWith(adapter)).snapshots(['p1']);

    final request = adapter.requests.single;
    expect(request.path, '/api/places/batch-snapshots');
    expect(request.contentType, Headers.jsonContentType);
    expect(request.data, ['p1']);
  });
}
