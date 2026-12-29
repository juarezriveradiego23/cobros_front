import 'package:decimal/decimal.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';

/// Error de una operación de ventas, pagos o caja (design §16.10). Extiende
/// [InventoryFailure] para caber en `OperationFailed.failure`; agrega el pago
/// (`paymentLine`) y el efectivo esperado de `insufficient_cash`. Dart puro.
class SalesFailure extends InventoryFailure {
  const SalesFailure(
    super.message, {
    super.code,
    super.statusCode,
    super.line,
    super.retryable,
    this.paymentLine,
    this.expectedCash,
    this.details = const {},
  });

  factory SalesFailure.from(Object error) {
    final e = ApiError.from(error);
    // Red, concurrent_update, auth, catálogo e inventario.
    final inv = InventoryFailure.from(error);
    final code = e.errorCode;
    final rawExpected = e.details['expectedCash'];
    final expected = rawExpected is String ? moneyFromJson(rawExpected) : null;
    final rawLine = e.details['paymentLine'];
    final server = e.messages.isEmpty ? null : e.messages.first;
    final String message;
    if (_serverMessageCodes.contains(code) && server != null) {
      message = server;
    } else if (code == 'insufficient_cash' && expected != null) {
      message =
          'El retiro es mayor que el efectivo esperado '
          '(${formatMxn(expected)}).';
    } else {
      message = messages[code] ?? inv.message;
    }
    return SalesFailure(
      message,
      code: code,
      statusCode: e.statusCode,
      line: inv.line,
      retryable: inv.retryable,
      paymentLine: rawLine is int ? rawLine : null,
      expectedCash: expected,
      details: e.details,
    );
  }

  /// Códigos cuyo mensaje de la API trae datos de la venta (partida, SKU,
  /// disponible, totales) y se muestra tal cual.
  static const Set<String> _serverMessageCodes = {
    'insufficient_stock',
    'invalid_quantity_precision',
    'variant_without_price',
    'insufficient_cash',
    'total_mismatch',
    'invalid_supervisor_credentials',
  };

  /// Mensaje de cada `errorCode` de ventas, pagos y caja (design §14).
  static const Map<String, String> messages = {
    // Venta y cobro.
    'cash_session_required':
        'No tienes una caja abierta; abre una caja para vender.',
    'cash_session_closed': 'La sesión de caja ya está cerrada.',
    'variant_without_price': 'La variante no tiene precio; no se puede vender.',
    'invalid_discount': 'El descuento no es válido para esta venta.',
    'invalid_sale_total':
        'El total de la venta debe ser mayor que cero y no superar '
        '\$9,999,999.99.',
    'total_mismatch':
        'Los precios cambiaron; revisa el total y vuelve a cobrar.',
    'discount_authorization_required':
        'El descuento supera el límite; pide la autorización de un '
        'supervisor.',
    'invalid_supervisor_credentials':
        'Usuario o PIN del supervisor incorrectos, o no tiene permiso para '
        'autorizar.',
    'insufficient_payment': 'Los pagos no cubren el total.',
    'non_cash_overpayment':
        'Los pagos con tarjeta o transferencia superan el total; solo el '
        'efectivo da cambio.',
    'cash_not_needed':
        'Los otros pagos ya cubren el total; quita el pago en efectivo.',
    'card_data_not_allowed':
        'La referencia parece un número de tarjeta; captura solo el número de '
        'autorización.',
    'invalid_payment_method': 'La forma de pago no está disponible.',
    'variant_not_found': 'No hay una variante activa con ese código.',
    // Ventas y pagos.
    'sale_not_found': 'La venta no existe.',
    'cancel_authorization_required':
        'Cancelar una venta requiere la autorización de un supervisor.',
    'sale_already_cancelled': 'La venta ya está cancelada.',
    'payment_not_found': 'El pago no existe.',
    'invalid_payment_state': 'El pago ya no está pendiente de verificación.',
    'refund_not_found': 'El reembolso no existe.',
    'invalid_refund_state':
        'El reembolso ya no está pendiente; se completó o se marcó como no '
        'procede.',
    // Cajas y sesiones.
    'cash_register_not_found': 'La caja no existe.',
    'cash_register_code_taken': 'Ya existe una caja con ese código.',
    'cash_register_in_use':
        'La caja tiene una sesión abierta; ciérrala primero.',
    'cash_register_inactive': 'La caja está desactivada.',
    'invalid_cash_register': 'La caja no existe.',
    'cash_session_not_found': 'La sesión de caja no existe.',
    'cash_session_not_owner':
        'Solo el cajero de la sesión puede registrar movimientos de '
        'efectivo.',
    'cash_register_busy': 'La caja ya tiene una sesión abierta.',
    'cash_session_already_open': 'Ya tienes una sesión de caja abierta.',
    'insufficient_cash': 'El retiro es mayor que el efectivo esperado.',
    // Datos del ticket.
    'branch_not_found': 'La sucursal no existe o está inactiva.',
    'idempotency_key_reused':
        'Esa operación ya se registró con otros datos; vuelve a capturarla.',
  };

  /// Pago (1…5) que causó el error, si la API lo indica.
  final int? paymentLine;

  /// `details.expectedCash` de `insufficient_cash`.
  final Decimal? expectedCash;

  /// Detalles del cuerpo de error (`quote` de `total_mismatch`,
  /// `maxDiscountPercent`, `missing`, …).
  final Map<String, Object?> details;

  @override
  String toString() =>
      'SalesFailure($code, línea $line, pago $paymentLine: $message)';
}
