import 'package:dio/dio.dart';

import 'access_token_store.dart';

const refreshPath = '/api/auth/refresh';

/// True when a request failed without any answer from the server.
bool isUnreachable(DioException e) =>
    e.response == null &&
    const {
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionError,
    }.contains(e.type);

/// Exchanges the refresh cookie for a new access token.
///
/// Single-flight: concurrent callers share one request. The result is dropped
/// if the user logged out (token store version changed) while it was in flight.
class TokenRefresher {
  TokenRefresher(this._dio, this._store);

  /// Plain Dio (no auth interceptor) sharing the app cookie jar.
  final Dio _dio;
  final AccessTokenStore _store;
  Future<String?>? _inFlight;

  Future<String?> refresh() => _inFlight ??= _run().whenComplete(() {
    _inFlight = null;
  });

  Future<String?> _run() async {
    final startVersion = _store.version;
    try {
      final response = await _dio.post<Map<String, dynamic>>(refreshPath);
      final data = response.data?['data'];
      final token = data is Map ? data['accessToken'] as String? : null;
      if (token == null || token.isEmpty) {
        _store.clear();
        return null;
      }
      if (_store.version != startVersion) {
        return null; // logged out / re-logged in while refreshing: discard
      }
      _store.set(token);
      return token;
    } on DioException catch (e) {
      // The server was not reached: that says nothing about the session, so
      // let the caller report a network problem instead of signing out.
      if (isUnreachable(e)) rethrow;
      _store.clear();
      return null;
    } catch (_) {
      // Storage or malformed-response failures mean "no session".
      _store.clear();
      return null;
    }
  }
}
