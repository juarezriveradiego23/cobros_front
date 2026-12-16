import 'package:dio/dio.dart';

/// Crea un cliente HTTP para el backend.
///
/// Es Dart puro (sin Flutter) para poder usarlo también desde `tool/`.
Dio createDio(String baseUrl) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      headers: const {
        Headers.acceptHeader: Headers.jsonContentType,
        Headers.contentTypeHeader: Headers.jsonContentType,
      },
    ),
  );
}
