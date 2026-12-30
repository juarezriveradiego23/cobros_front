import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_failure.dart';

/// Error de una operación de compras (design de compras §10 y §15.2).
/// Extiende [InventoryFailure] para caber en `OperationFailed.failure` (como
/// `SalesFailure`): misma `line` para marcar la partida y el mismo
/// `retryable` (red, 5xx y `concurrent_update` se reintentan con la misma
/// clave). Dart puro.
class PurchaseFailure extends InventoryFailure {
  const PurchaseFailure(
    super.message, {
    super.code,
    super.statusCode,
    super.line,
    super.retryable,
    this.details = const {},
  });

  factory PurchaseFailure.from(Object error) {
    final e = ApiError.from(error);
    // Red, concurrent_update, auth, catálogo e inventario.
    final inv = InventoryFailure.from(error);
    final code = e.errorCode;
    final server = e.messages.isEmpty ? null : e.messages.first.trim();
    final String message;
    if (_serverMessageCodes.contains(code) &&
        server != null &&
        server.isNotEmpty) {
      message = server.endsWith('.') ? server : '$server.';
    } else {
      message = messages[code] ?? SupplierFailure.messages[code] ?? inv.message;
    }
    return PurchaseFailure(
      message,
      code: code,
      statusCode: e.statusCode,
      line: inv.line,
      retryable: inv.retryable,
      details: e.details,
    );
  }

  /// Códigos cuyo mensaje de la API trae la partida, el SKU, el pendiente,
  /// el folio de la recepción o el estado de la orden, y se muestra tal cual.
  static const Set<String> _serverMessageCodes = {
    'receipt_exceeds_pending',
    'duplicate_supplier_invoice',
    'invalid_variant',
    'invalid_discount',
    'purchase_amount_out_of_range',
    'invalid_quantity_precision',
    'invalid_purchase_item',
    'invalid_document_state',
    'invalid_warehouse',
    'invalid_rfc',
  };

  /// Mensaje de cada `errorCode` de compras (también cuando la API no manda
  /// el suyo).
  static const Map<String, String> messages = {
    'purchase_order_not_found': 'La orden de compra no existe.',
    'invalid_supplier': 'El proveedor no existe o está inactivo.',
    'invalid_purchase_item': 'Una partida no es de esta orden de compra.',
    'invalid_discount':
        'El descuento de una partida debe ser mayor que 0 y no puede superar '
        'su importe.',
    'invalid_purchase_total':
        'El total de la orden de compra debe ser mayor que cero.',
    'purchase_amount_out_of_range':
        'El importe supera el máximo permitido (\$9,999,999.99).',
    'purchase_order_changed': 'La orden cambió; revísala antes de autorizar.',
    'receipt_exceeds_pending':
        'La cantidad recibida supera lo pendiente de la partida.',
    'duplicate_supplier_invoice':
        'Esa factura de ese proveedor ya está registrada.',
    'invalid_variant': 'La variante de una partida no existe o está inactiva.',
    'invalid_warehouse':
        'El almacén no existe, está inactivo o es de otra sucursal.',
    'warehouse_has_open_purchase_orders':
        'El almacén es destino de órdenes de compra abiertas; ciérralas o '
        'cancélalas primero.',
    'invalid_document_state':
        'La orden de compra ya no admite esta operación; recarga para ver su '
        'estado.',
    'idempotency_key_reused':
        'Esa operación ya se registró con otros datos; vuelve a capturarla.',
  };

  /// Detalles del cuerpo de error (`sku`, `pending`, `receiptFolio`, …).
  final Map<String, Object?> details;

  @override
  String toString() => 'PurchaseFailure($code, línea $line: $message)';
}
