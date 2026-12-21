import 'package:cobros_front/core/network/api_error.dart';

/// Error de una operación con la API, con el mensaje en español que ve el
/// usuario. Dart puro.
class AuthFailure {
  const AuthFailure(this.message, {this.code, this.statusCode});

  factory AuthFailure.from(Object error) {
    final e = ApiError.from(error);
    if (e.isNetwork) return const AuthFailure(networkMessage);
    return AuthFailure(
      messageFor(e),
      code: e.errorCode,
      statusCode: e.statusCode,
    );
  }

  static const String networkMessage = 'No se pudo conectar con el servidor';
  static const String sessionExpiredMessage =
      'Tu sesión expiró, inicia sesión de nuevo';
  static const String unknownMessage =
      'Ocurrió un error inesperado. Intenta de nuevo.';

  /// Mensaje de cada `errorCode` del catálogo de la API.
  static const Map<String, String> messages = {
    'validation_failed': 'Revisa los datos capturados.',
    'pin_policy_violation':
        'El PIN no puede ser seis dígitos iguales ni una secuencia '
        'consecutiva, y debe ser distinto del actual.',
    'invalid_current_pin':
        'El PIN actual no es correcto y el PIN nuevo no se guardó. Escribe '
        'el PIN con el que iniciaste sesión y después el PIN nuevo.',
    'invalid_branch': 'La sucursal no existe o está inactiva.',
    'invalid_role': 'Alguno de los roles seleccionados no existe.',
    'cannot_reset_own_pin':
        'No puedes restablecer tu propio PIN; usa la opción de cambiar PIN.',
    'refresh_token_required': sessionExpiredMessage,
    'invalid_credentials': 'Usuario o PIN incorrectos.',
    'invalid_refresh_token': sessionExpiredMessage,
    'missing_credentials': sessionExpiredMessage,
    'permission_denied': 'No tienes permiso para realizar esta acción.',
    'pin_change_required': 'Debes cambiar tu PIN antes de continuar.',
    'insufficient_privilege':
        'No puedes asignar roles ni administrar a un usuario con más '
        'permisos que los tuyos.',
    'account_locked':
        'Tu cuenta está bloqueada por intentos fallidos. Espera 15 minutos o '
        'pide a un administrador que restablezca tu PIN.',
    'csrf_header_required':
        'El servidor rechazó la petición (falta la cabecera del cliente web).',
    'origin_not_allowed':
        'El servidor no acepta peticiones desde este origen. Revisa '
        'CORS_ORIGINS en la API.',
    'user_not_found': 'El usuario no existe.',
    'username_taken': 'Ese nombre de usuario ya existe.',
    'employee_number_taken': 'Ese número de empleado ya está asignado.',
    'last_admin':
        'La organización debe conservar al menos un administrador activo.',
    'cannot_deactivate_self': 'No puedes desactivar tu propia cuenta.',
    'too_many_requests': 'Demasiados intentos. Espera un momento.',
  };

  static String messageFor(ApiError e) {
    final code = e.errorCode;
    if (code == 'too_many_requests' && e.retryAfterSeconds != null) {
      return 'Demasiados intentos. Espera ${e.retryAfterSeconds} segundos e '
          'intenta de nuevo.';
    }
    if (code == 'validation_failed' && e.messages.isNotEmpty) {
      return 'Revisa los datos: ${e.messages.join('; ')}';
    }
    final known = code == null ? null : messages[code];
    if (known != null) return known;
    // 401 sin código: access token vencido o inválido.
    if (e.statusCode == 401) return sessionExpiredMessage;
    return unknownMessage;
  }

  final String message;

  /// `errorCode` de la API, si lo hubo.
  final String? code;
  final int? statusCode;

  @override
  String toString() => 'AuthFailure($code: $message)';
}
