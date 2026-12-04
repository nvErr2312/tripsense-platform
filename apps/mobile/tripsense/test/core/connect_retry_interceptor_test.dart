import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip/core/network/connect_retry_interceptor.dart';

/// Fails the first [failures] calls with [type], then answers 200.
class _FlakyAdapter implements HttpClientAdapter {
  _FlakyAdapter(this.failures, this.type);

  final int failures;
  final DioExceptionType type;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (calls <= failures) {
      throw DioException(requestOptions: options, type: type);
    }
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_FlakyAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  dio.interceptors.add(ConnectRetryInterceptor(dio));
  return dio;
}

void main() {
  test('a connect timeout is retried, also for writes', () async {
    final adapter = _FlakyAdapter(2, DioExceptionType.connectionTimeout);
    final response = await _dio(adapter).post<String>('http://x/api/a');
    expect(response.statusCode, 200);
    expect(adapter.calls, 3);
  });

  test('gives up after two retries', () async {
    final adapter = _FlakyAdapter(5, DioExceptionType.connectionTimeout);
    await expectLater(
      _dio(adapter).get<String>('http://x/api/a'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 3);
  });

  test('a dropped connection does not repeat a write', () async {
    final adapter = _FlakyAdapter(1, DioExceptionType.connectionError);
    await expectLater(
      _dio(adapter).post<String>('http://x/api/a'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });

  test('a response timeout is not retried', () async {
    final adapter = _FlakyAdapter(1, DioExceptionType.receiveTimeout);
    await expectLater(
      _dio(adapter).get<String>('http://x/api/a'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });
}
