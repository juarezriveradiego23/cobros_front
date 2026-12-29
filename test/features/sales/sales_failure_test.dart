import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Códigos de ventas, pagos y caja del catálogo de errores (design §14).
const _codes = [
  'cash_session_required',
  'cash_session_closed',
  'variant_without_price',
  'invalid_discount',
  'invalid_sale_total',
  'total_mismatch',
  'discount_authorization_required',
  'invalid_supervisor_credentials',
  'insufficient_payment',
  'non_cash_overpayment',
  'cash_not_needed',
  'card_data_not_allowed',
  'invalid_payment_method',
  'idempotency_key_reused',
  'sale_not_found',
  'cancel_authorization_required',
  'sale_already_cancelled',
  'payment_not_found',
  'invalid_payment_state',
  'cash_register_not_found',
  'cash_register_code_taken',
  'cash_register_in_use',
  'cash_register_inactive',
  'invalid_cash_register',
  'cash_session_not_found',
  'cash_session_not_owner',
  'cash_register_busy',
  'cash_session_already_open',
  'insufficient_cash',
  'variant_not_found',
  'branch_not_found',
];

SalesFailure _from(
  String? code, {
  int status = 409,
  String? message,
  Map<String, Object?> details = const {},
}) => SalesFailure.from(
  ApiError(
    statusCode: status,
    errorCode: code,
    messages: message == null ? const [] : [message],
    details: details,
  ),
);

void main() {
  test(
    'cada código de caja y venta tiene su mensaje, distinto del genérico',
    () {
      for (final code in _codes) {
        final failure = _from(code);
        expect(SalesFailure.messages[code], isNotNull, reason: code);
        expect(failure.message, SalesFailure.messages[code], reason: code);
        expect(
          failure.message,
          isNot(AuthFailure.unknownMessage),
          reason: code,
        );
        expect(failure.code, code);
        expect(failure.retryable, isFalse, reason: code);
      }
    },
  );

  test('paymentLine y expectedCash salen de los detalles', () {
    final card = _from(
      'card_data_not_allowed',
      status: 400,
      details: {'paymentLine': 2},
    );
    expect(card.paymentLine, 2);
    expect(card.line, isNull);

    final cash = _from(
      'insufficient_cash',
      details: {'expectedCash': '350.00'},
    );
    expect(cash.expectedCash, Decimal.parse('350.00'));
    expect(
      cash.message,
      'El retiro es mayor que el efectivo esperado (\$350.00).',
    );

    final stock = _from(
      'insufficient_stock',
      message: 'Partida 2 (REF-600): no hay existencia suficiente',
      details: {'line': 2, 'sku': 'REF-600', 'available': '1'},
    );
    expect(stock.line, 2);
    expect(stock.message, 'Partida 2 (REF-600): no hay existencia suficiente');
  });

  test('los códigos con datos en el mensaje usan el texto del servidor', () {
    for (final code in [
      'insufficient_cash',
      'total_mismatch',
      'invalid_supervisor_credentials',
      'variant_without_price',
    ]) {
      expect(
        _from(code, message: 'Texto del servidor').message,
        'Texto del servidor',
        reason: code,
      );
    }
    // Los demás usan el mensaje de la app aunque la API mande otro.
    expect(
      _from('cash_register_busy', message: 'otro').message,
      SalesFailure.messages['cash_register_busy'],
    );
  });

  test('total_mismatch conserva la cotización en los detalles', () {
    final failure = _from(
      'total_mismatch',
      details: {
        'total': '260.00',
        'quote': {'total': '260.00'},
      },
    );
    expect(failure.details['quote'], {'total': '260.00'});
  });

  test('código desconocido, validación y red caen en InventoryFailure', () {
    expect(
      _from('algo_nuevo').message,
      InventoryFailure.from(const ApiError(statusCode: 409, errorCode: 'x'))
          .message,
    );
    expect(
      _from(
        'validation_failed',
        status: 400,
        message: 'reason debe tener de 1 a 200 caracteres',
      ).message,
      'Revisa los datos: reason debe tener de 1 a 200 caracteres',
    );
    expect(
      _from('warehouse_in_use').message,
      AuthFailure.messages['warehouse_in_use'],
    );

    final network = SalesFailure.from(const ApiError(isNetwork: true));
    expect(network.message, AuthFailure.networkMessage);
    expect(network.retryable, isTrue);

    final concurrent = _from(
      'concurrent_update',
      message:
          'Otra operación modificó la caja al mismo tiempo; vuelve a '
          'intentarlo',
    );
    expect(concurrent.retryable, isTrue);
    expect(concurrent.message.endsWith('intentarlo.'), isTrue);
    expect(_from(null, status: 503).retryable, isTrue);
  });

  test('es un InventoryFailure', () {
    expect(_from('cash_session_closed'), isA<InventoryFailure>());
  });
}
