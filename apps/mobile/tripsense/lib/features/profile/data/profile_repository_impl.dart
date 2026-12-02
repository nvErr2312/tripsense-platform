import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/gateway_client.dart';
import '../domain/profile.dart';
import '../domain/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepositoryImpl(ref.watch(gatewayClientProvider)),
);

class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._dio);

  final Dio _dio;

  UserProfile _parse(Response<Map<String, dynamic>> response) =>
      UserProfile.fromJson(asJsonMap(response.data?['data']));

  @override
  Future<UserProfile> load(String userId) => guardApi(
    () async => _parse(
      await _dio.get<Map<String, dynamic>>('/api/users/profile/$userId'),
    ),
  );

  @override
  Future<UserProfile> update(ProfileUpdate update) => guardApi(
    () async => _parse(
      await _dio.put<Map<String, dynamic>>(
        '/api/users/profile',
        data: update.toJson(),
      ),
    ),
  );
}
