import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Respuesta falsa de [RoutingHttpAdapter].
class FakeResponse {
  const FakeResponse(
    this.statusCode, [
    this.body,
    this.delay = Duration.zero,
    this.headers = const {},
  ]) : networkError = false;

  /// Simula un servidor apagado (sin respuesta).
  const FakeResponse.networkError()
    : statusCode = 0,
      body = null,
      delay = Duration.zero,
      headers = const {},
      networkError = true;

  final int statusCode;
  final Object? body;
  final Duration delay;
  final Map<String, String> headers;
  final bool networkError;
}

typedef FakeHandler = FutureOr<FakeResponse> Function(RequestOptions options);

/// Adaptador HTTP falso con respuestas por método y ruta, registro de
/// peticiones y retrasos opcionales. Una ruta sin handler responde 404.
class RoutingHttpAdapter implements HttpClientAdapter {
  final Map<String, FakeHandler> _routes = {};

  /// Peticiones recibidas, en orden.
  final List<RequestOptions> requests = [];

  /// Registra la respuesta de `method path` (p. ej. `POST /api/v1/auth/login`).
  void on(String method, String path, FakeHandler handler) {
    _routes['$method $path'] = handler;
  }

  /// Número de peticiones a `method path`.
  int count(String method, String path) =>
      requests.where((r) => r.method == method && r.uri.path == path).length;

  /// Última petición a `method path`.
  RequestOptions last(String method, String path) =>
      requests.lastWhere((r) => r.method == method && r.uri.path == path);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final handler = _routes['${options.method} ${options.uri.path}'];
    final response = handler == null
        ? const FakeResponse(404, {'message': 'Not Found', 'statusCode': 404})
        : await handler(options);
    if (response.delay > Duration.zero) {
      await Future<void>.delayed(response.delay);
    }
    if (response.networkError) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'connection refused',
      );
    }
    return ResponseBody.fromString(
      response.body == null ? '' : jsonEncode(response.body),
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final e in response.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
