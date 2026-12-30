import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';

ApiError _error(
  int status,
  String code,
  String message, [
  Map<String, Object?> details = const {},
]) => ApiError(
  statusCode: status,
  errorCode: code,
  messages: [message],
  details: details,
);

void main() {
  test('receipt_exceeds_pending: mensaje de la API, partida y pendiente', () {
    final f = PurchaseFailure.from(
      _error(
        409,
        'receipt_exceeds_pending',
        'Partida 2 (DEMOB-PIN-BL): se reciben 3 y quedan pendientes 2',
        {'line': 2, 'sku': 'DEMOB-PIN-BL', 'pending': '2'},
      ),
    );
    expect(f, isA<InventoryFailure>());
    expect(
      f.message,
      'Partida 2 (DEMOB-PIN-BL): se reciben 3 y quedan pendientes 2.',
    );
    expect(f.line, 2);
    expect(f.details['pending'], '2');
    expect(f.retryable, isFalse);
  });

  test('duplicate_supplier_invoice con el folio de la recepción', () {
    final f = PurchaseFailure.from(
      _error(
        409,
        'duplicate_supplier_invoice',
        'Esa factura de ese proveedor ya está registrada en la recepción '
            'RC-MATRIZ-000001',
        {'receiptFolio': 'RC-MATRIZ-000001'},
      ),
    );
    expect(f.message, contains('RC-MATRIZ-000001'));
    expect(f.details['receiptFolio'], 'RC-MATRIZ-000001');
    expect(f.line, isNull);
  });

  test('purchase_order_changed, invalid_variant, invalid_discount e '
      'invalid_quantity_precision', () {
    expect(
      PurchaseFailure.from(
        _error(409, 'purchase_order_changed', 'La orden cambió'),
      ).message,
      'La orden cambió; revísala antes de autorizar.',
    );
    final variant = PurchaseFailure.from(
      _error(
        409,
        'invalid_variant',
        'Partida 1 (DEMOB-PIN-BL): la variante o su producto está inactivo',
        {'line': 1, 'sku': 'DEMOB-PIN-BL'},
      ),
    );
    expect(variant.message, contains('está inactivo'));
    expect(variant.line, 1);
    final discount = PurchaseFailure.from(
      _error(
        400,
        'invalid_discount',
        'El descuento de la partida 3 debe ser mayor que 0 y no puede superar '
            'su importe',
        {'line': 3},
      ),
    );
    expect(discount.line, 3);
    expect(discount.message, startsWith('El descuento de la partida 3'));
    final precision = PurchaseFailure.from(
      _error(
        400,
        'invalid_quantity_precision',
        'Partida 1: la unidad admite 0 decimales',
        {'line': 1},
      ),
    );
    expect(precision.line, 1);
    expect(precision.message, 'Partida 1: la unidad admite 0 decimales.');
  });

  test('sin mensaje de la API usa el propio; proveedores e inventario '
      'también', () {
    expect(
      PurchaseFailure.from(
        const ApiError(statusCode: 409, errorCode: 'receipt_exceeds_pending'),
      ).message,
      PurchaseFailure.messages['receipt_exceeds_pending'],
    );
    expect(
      PurchaseFailure.from(
        _error(404, 'supplier_not_found', 'El proveedor no existe'),
      ).message,
      'El proveedor no existe.',
    );
    expect(
      PurchaseFailure.from(
        _error(404, 'warehouse_not_found', 'El almacén no existe'),
      ).message,
      'El almacén no existe.',
    );
  });

  test('red, 5xx y concurrent_update se reintentan con la misma clave', () {
    expect(
      PurchaseFailure.from(const ApiError(isNetwork: true)).retryable,
      isTrue,
    );
    expect(
      PurchaseFailure.from(const ApiError(statusCode: 500)).retryable,
      isTrue,
    );
    final concurrent = PurchaseFailure.from(
      _error(409, 'concurrent_update', 'Otro usuario modificó la orden'),
    );
    expect(concurrent.retryable, isTrue);
    expect(concurrent.message, 'Otro usuario modificó la orden.');
    expect(
      PurchaseFailure.from(
        _error(
          409,
          'invalid_document_state',
          'La orden de compra está '
              'cancelada y no admite esta operación',
        ),
      ).retryable,
      isFalse,
    );
  });
}
