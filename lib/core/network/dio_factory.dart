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
      // Sin Content-Type por defecto: en web, un GET con ese header obliga al
      // navegador a hacer un preflight OPTIONS. Dio lo agrega solo cuando la
      // petición lleva un cuerpo JSON.
      headers: const {Headers.acceptHeader: Headers.jsonContentType},
    ),
  );
}
