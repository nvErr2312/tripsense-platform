import 'dart:convert';

import 'package:dio/dio.dart';

/// One server-sent event (`event:` name plus joined `data:` lines).
class SseEvent {
  const SseEvent({required this.event, required this.data});

  /// `message` when the server sent no `event:` line.
  final String event;
  final String data;
}

/// Parses an SSE byte stream. Comment lines (`: heartbeat`) are skipped and
/// events are emitted on the blank line that terminates them.
Stream<SseEvent> parseSse(Stream<List<int>> bytes) async* {
  String? event;
  var data = StringBuffer();
  var hasData = false;
  await for (final line
      in bytes
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (hasData) {
        yield SseEvent(event: event ?? 'message', data: data.toString());
      }
      event = null;
      data = StringBuffer();
      hasData = false;
    } else if (line.startsWith(':')) {
      continue;
    } else if (line.startsWith('event:')) {
      event = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      if (hasData) data.write('\n');
      data.write(line.substring(5).trimLeft());
      hasData = true;
    }
  }
}

/// Opens an SSE endpoint on [dio] and returns its events. Connection errors
/// surface as [DioException] for the caller to map or retry.
Stream<SseEvent> openSse(
  Dio dio,
  String path, {
  String method = 'GET',
  Object? body,
  Map<String, Object?>? query,
  CancelToken? cancelToken,
}) async* {
  final response = await dio.request<ResponseBody>(
    path,
    data: body,
    queryParameters: query,
    cancelToken: cancelToken,
    options: Options(
      method: method,
      responseType: ResponseType.stream,
      receiveTimeout: Duration.zero,
      headers: const {'Accept': 'text/event-stream'},
    ),
  );
  yield* parseSse(response.data!.stream);
}
