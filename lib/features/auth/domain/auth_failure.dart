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
    // Catálogo
    'invalid_category': 'La categoría no existe o está inactiva.',
    'invalid_brand': 'La marca no existe o está inactiva.',
    'invalid_unit': 'La unidad no existe o está inactiva.',
    'invalid_category_parent':
        'La categoría padre no es válida: debe estar activa, no ser la misma '
        'categoría ni una de sus subcategorías y no pasar de 3 niveles.',
    'product_not_found': 'El producto no existe.',
    'variant_not_found': 'La variante no existe.',
    'image_not_found': 'La imagen no existe.',
    'category_not_found': 'La categoría no existe.',
    'brand_not_found': 'La marca no existe.',
    'unit_not_found': 'La unidad no existe.',
    'barcode_not_found': 'No hay un producto activo con ese código.',
    'sku_taken': 'Ya existe una variante con ese SKU en la organización.',
    'barcode_taken': 'Ese código de barras ya está asignado a otra variante.',
    'last_active_variant':
        'El producto debe conservar al menos una variante activa.',
    'too_many_variants': 'Un producto admite hasta 50 variantes.',
    'too_many_barcodes': 'Una variante admite hasta 10 códigos de barras.',
    'too_many_images': 'Un producto admite hasta 10 imágenes.',
    'barcode_sequence_exhausted':
        'Se agotaron los códigos internos de la organización.',
    'category_name_taken':
        'Ya existe una categoría con ese nombre en el mismo nivel.',
    'brand_name_taken': 'Ya existe una marca con ese nombre.',
    'unit_code_taken': 'Ya existe una unidad con ese código.',
    'concurrent_update':
        'Otro usuario modificó el producto al mismo tiempo; vuelve a '
        'intentarlo.',
    'image_too_large': 'La imagen supera el tamaño máximo permitido.',
    'unsupported_image_type': 'Solo se aceptan imágenes JPEG, PNG o WebP.',
    'storage_unavailable':
        'El almacenamiento de imágenes no está disponible; intenta más tarde.',
    // Inventario
    'warehouse_not_found': 'El almacén no existe.',
    'adjustment_not_found': 'El ajuste no existe.',
    'transfer_not_found': 'La transferencia no existe.',
    'invalid_warehouse': 'El almacén no existe o está inactivo.',
    'invalid_transfer_warehouses':
        'El almacén de origen y el de destino deben ser distintos.',
    'invalid_variant': 'La variante de una partida no existe.',
    'invalid_quantity_precision':
        'La cantidad tiene más decimales de los que admite la unidad.',
    'insufficient_stock': 'No hay existencia suficiente.',
    'unit_cost_required':
        'Captura el costo unitario; la variante no tiene costo promedio en '
        'este almacén.',
    'initial_stock_exists':
        'La variante ya tiene movimientos en este almacén; usa un ajuste de '
        'corrección.',
    'invalid_document_state':
        'El documento ya no admite esta operación; recarga para ver su '
        'estado.',
    'idempotency_key_reused':
        'Esa clave de idempotencia ya se usó en otra operación.',
    'warehouse_code_taken': 'Ya existe un almacén con ese código.',
    'warehouse_is_default':
        'No se puede desactivar el almacén predeterminado; marca otro '
        'primero.',
    'warehouse_has_stock':
        'El almacén tiene existencias o reservas; déjalas en cero antes de '
        'desactivarlo.',
    'warehouse_has_open_transfers':
        'El almacén tiene transferencias enviadas sin recibir.',
    'warehouse_in_use':
        'Una caja activa usa este almacén; cámbiale el almacén o desactívala '
        'primero.',
    'unit_change_blocked':
        'No se puede cambiar la unidad: el producto ya tiene movimientos de '
        'inventario.',
    'unit_in_use':
        'No se puede reducir la precisión: hay productos con esta unidad que '
        'ya tienen movimientos de inventario.',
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
    // El máximo sale de IMAGE_MAX_BYTES de la API: se usa su mensaje.
    if (code == 'image_too_large' && e.messages.isNotEmpty) {
      final server = e.messages.first;
      return server.endsWith('.') ? server : '$server.';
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
