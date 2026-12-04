import 'package:dio/dio.dart';

/// Retries requests that failed while opening the connection, which happens on
/// flaky mobile networks.
///
/// A connect timeout means the request never reached the server, so any method
/// is safe to send again. Other connection errors can happen after the server
/// received the request, so only reads are retried for those. Response
/// timeouts and HTTP error statuses are never retried.
class ConnectRetryInterceptor extends Interceptor {
  ConnectRetryInterceptor(this._dio, {this.maxRetries = 2});

  final Dio _dio;
  final int maxRetries;

  static const _attemptKey = 'connectAttempt';

  bool _canRetry(DioException err) {
    final request = err.requestOptions;
    if (request.data is FormData) return false; // a stream can't be re-sent
    return switch (err.type) {
      DioExceptionType.connectionTimeout => true,
      DioExceptionType.connectionError => request.method == 'GET',
      _ => false,
    };
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final attempt = request.extra[_attemptKey] as int? ?? 0;
    if (attempt >= maxRetries || !_canRetry(err)) return handler.next(err);

    request.extra[_attemptKey] = attempt + 1;
    request.headers.remove('cookie'); // the cookie manager adds it again
    try {
      handler.resolve(await _dio.fetch<dynamic>(request));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}
