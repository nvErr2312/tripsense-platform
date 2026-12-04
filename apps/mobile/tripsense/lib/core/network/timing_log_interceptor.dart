import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Debug-only request timing, to find slow or hanging calls.
///
/// Logs method, masked path, status/error type and duration. Never headers,
/// query strings or bodies (see docs/ERROR_HANDLING_AND_LOGGING_STANDARDS.md).
class TimingLogInterceptor extends Interceptor {
  TimingLogInterceptor(this.client, {void Function(String)? log})
    : _log = log ?? debugPrint;

  /// Which Dio instance this is, e.g. `api` or `refresh`.
  final String client;
  final void Function(String) _log;

  static const _startKey = 'timingStart';
  static const _idKey = 'timingId';
  static int _sequence = 0;

  static final _idSegment = RegExp(
    r'^(\d+|[0-9a-fA-F]{24}|[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}|[A-Za-z0-9_-]{25,})$',
  );

  /// `/api/trips/<uuid>?x=1` -> `/api/trips/:id`.
  static String maskPath(String path) {
    final clean = Uri.tryParse(path)?.path ?? '';
    return clean
        .split('/')
        .map((s) => _idSegment.hasMatch(s) ? ':id' : s)
        .join('/');
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now();
    options.extra[_idKey] = ++_sequence;
    _log('[net] #$_sequence $client > ${_name(options)}');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _done(response.requestOptions, '${response.statusCode}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _done(
      err.requestOptions,
      '${err.response?.statusCode ?? '-'} ${err.type.name}',
    );
    handler.next(err);
  }

  String _name(RequestOptions o) => '${o.method} ${maskPath(o.path)}';

  void _done(RequestOptions options, String result) {
    final start = options.extra[_startKey];
    final ms = start is DateTime
        ? DateTime.now().difference(start).inMilliseconds
        : -1;
    _log(
      '[net] #${options.extra[_idKey]} $client < ${_name(options)} '
      '$result ${ms}ms',
    );
  }
}
