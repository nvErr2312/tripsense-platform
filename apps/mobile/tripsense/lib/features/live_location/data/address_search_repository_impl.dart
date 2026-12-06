import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';
import '../domain/address_search.dart';

final addressSearchRepositoryProvider = Provider<AddressSearchRepository>(
  (ref) => AddressSearchRepositoryImpl(ref.watch(gatewayClientProvider)),
);

const _base = '/api/places/address';

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

double? _number(Object? value) {
  if (value is! num) return null;
  final v = value.toDouble();
  return v.isFinite ? v : null;
}

AddressSuggestion? suggestionFromJson(Object? json) {
  if (json is! Map) return null;
  final id = _text(json['placeId']);
  final address = _text(json['address']);
  if (id == null || address == null) return null;
  return AddressSuggestion(
    placeId: id,
    title: _text(json['title']) ?? address,
    address: address,
  );
}

ResolvedAddress? resolvedFromJson(Object? json) {
  final base = suggestionFromJson(json);
  if (base == null || json is! Map) return null;
  final lat = _number(json['lat']);
  final lng = _number(json['lng']);
  if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
    return null;
  }
  return ResolvedAddress(
    placeId: base.placeId,
    title: base.title,
    address: base.address,
    lat: lat,
    lng: lng,
  );
}

class AddressSearchRepositoryImpl implements AddressSearchRepository {
  AddressSearchRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<List<AddressSuggestion>> suggest(
    String query, {
    ({double lat, double lng})? near,
  }) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_base/suggestions',
      queryParameters: {
        'q': cleanAddressQuery(query),
        'lat': ?near?.lat,
        'lng': ?near?.lng,
      },
    );
    final data = response.data?['data'];
    return [
      for (final item in (data is List ? data : const <Object?>[]))
        ?suggestionFromJson(item),
    ];
  });

  @override
  Future<ResolvedAddress> resolve(String placeId) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_base/resolve',
      queryParameters: {'placeId': placeId},
    );
    final address = resolvedFromJson(response.data?['data']);
    if (address == null) {
      throw const FormatException('unusable address');
    }
    return address;
  });
}
