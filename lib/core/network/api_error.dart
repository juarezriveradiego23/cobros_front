import 'package:dio/dio.dart';

/// Error de la API ya interpretado. Dart puro, sin Flutter.
///
/// El cuerpo de error de la API es `{ statusCode, message, error?, errorCode }`;
/// en `validation_failed`, `message` es una lista de textos.
class ApiError implements Exception {
  const ApiError({
    this.statusCode,
    this.errorCode,
    this.messages = const [],
    this.retryAfterSeconds,
    this.isNetwork = false,
    this.details = const {},
  });

  /// Claves del cuerpo que no son parte del formato común.
  static const Set<String> _commonKeys = {
    'statusCode',
    'message',
    'error',
    'errorCode',
  };

  /// Si el interceptor adjuntó la causa (la renovación no se pudo hacer), esa
  /// causa es el error que ve el usuario.
  factory ApiError.fromDio(DioException e) {
    if (e.error case final ApiError cause) return cause;
    final response = e.response;
    if (response == null) return const ApiError(isNetwork: true);
    final body = response.data;
    String? errorCode;
    var messages = const <String>[];
    var details = const <String, Object?>{};
    if (body is Map) {
      details = {
        for (final e in body.entries)
          if (!_commonKeys.contains(e.key)) '${e.key}': e.value,
      };
      final code = body['errorCode'];
      if (code is String) errorCode = code;
      final message = body['message'];
      if (message is String) {
        messages = [message];
      } else if (message is List) {
        messages = [for (final m in message) '$m'];
      }
    }
    final retryAfter = response.headers.value('retry-after');
    return ApiError(
      statusCode: response.statusCode,
      errorCode: errorCode,
      messages: messages,
      retryAfterSeconds: retryAfter == null ? null : int.tryParse(retryAfter),
      details: details,
    );
  }

  /// Convierte cualquier error de una llamada a la API en [ApiError].
  static ApiError from(Object error) => switch (error) {
    ApiError() => error,
    DioException() => ApiError.fromDio(error),
    _ => const ApiError(),
  };

  /// `null` si no hubo respuesta (sin red, tiempo agotado).
  final int? statusCode;
  final String? errorCode;

  /// Mensajes del servidor (en español), si los hay.
  final List<String> messages;

  /// Segundos de la cabecera `Retry-After` de un 429.
  final int? retryAfterSeconds;

  /// No hubo respuesta del servidor.
  final bool isNetwork;

  /// Claves del cuerpo distintas de `statusCode`, `message`, `error` y
  /// `errorCode` (p. ej. `line`, `sku`, `available` del inventario).
  final Map<String, Object?> details;

  @override
  String toString() =>
      'ApiError(status: $statusCode, errorCode: $errorCode'
      '${isNetwork ? ', red' : ''})';
}
