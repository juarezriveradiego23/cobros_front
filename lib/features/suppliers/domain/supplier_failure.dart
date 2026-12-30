import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';

/// Error de una operación de proveedores (design de compras §15.1): los
/// mensajes de [AuthFailure] más los de proveedores. `invalid_rfc` usa el
/// mensaje de la API (dice si es el formato o la fecha). Dart puro.
class SupplierFailure extends AuthFailure {
  const SupplierFailure(super.message, {super.code, super.statusCode});

  factory SupplierFailure.from(Object error) {
    final e = ApiError.from(error);
    final base = AuthFailure.from(e);
    final code = e.errorCode;
    final server = e.messages.isEmpty ? null : e.messages.first;
    final String message;
    if (code == 'invalid_rfc' && server != null) {
      message = server;
    } else {
      message = messages[code] ?? base.message;
    }
    return SupplierFailure(message, code: code, statusCode: e.statusCode);
  }

  static const Map<String, String> messages = {
    'invalid_rfc': 'El RFC no es válido: revisa el formato del SAT y la fecha.',
    'supplier_rfc_taken': 'Ya existe un proveedor con ese RFC.',
    'supplier_not_found': 'El proveedor no existe.',
  };

  @override
  String toString() => 'SupplierFailure($code: $message)';
}
