import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';

/// Error de una operación de inventario: el mensaje de [AuthFailure] más la
/// partida (`line`) que lo causó, si la API la indica. Dart puro.
class InventoryFailure extends AuthFailure {
  const InventoryFailure(
    super.message, {
    super.code,
    super.statusCode,
    this.line,
    this.retryable = false,
  });

  factory InventoryFailure.from(Object error) {
    final e = ApiError.from(error);
    final base = AuthFailure.from(e);
    final code = e.errorCode;
    final String message;
    if (code == 'concurrent_update') {
      // La API distingue existencias y almacén predeterminado; sin mensaje,
      // el genérico (nunca el del catálogo, que habla del producto).
      final server = e.messages.isEmpty ? '' : e.messages.first.trim();
      message = server.isEmpty
          ? concurrentUpdateMessage
          : (server.endsWith('.') ? server : '$server.');
    } else if (_serverMessageCodes.contains(code) && e.messages.isNotEmpty) {
      message = e.messages.first;
    } else {
      message = base.message;
    }
    final line = e.details['line'];
    return InventoryFailure(
      message,
      code: code,
      statusCode: e.statusCode,
      line: line is int ? line : null,
      retryable:
          e.isNetwork ||
          (e.statusCode ?? 0) >= 500 ||
          code == 'concurrent_update',
    );
  }

  /// `concurrent_update` sin mensaje de la API.
  static const String concurrentUpdateMessage =
      'Otro usuario modificó este registro al mismo tiempo; vuelve a '
      'intentarlo.';

  /// Errores cuyo mensaje de la API trae la partida, el SKU y el disponible.
  static const Set<String> _serverMessageCodes = {
    'insufficient_stock',
    'invalid_quantity_precision',
    'unit_cost_required',
    'initial_stock_exists',
  };

  /// Partida (1…200) que causó el error; `null` si no aplica (p. ej. el
  /// mínimo).
  final int? line;

  /// Sin respuesta, error del servidor o `concurrent_update`: se puede
  /// reintentar con la misma clave de idempotencia.
  final bool retryable;

  @override
  String toString() => 'InventoryFailure($code, línea $line: $message)';
}
