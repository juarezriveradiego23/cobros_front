import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/pos/domain/payment_rules.dart';

Decimal _d(String value) => Decimal.parse(value);

PaymentInput _cash(String amount) =>
    PaymentInput(PaymentMethod.cash, _d(amount));
PaymentInput _card(String amount, [String reference = 'AUT-123456']) =>
    PaymentInput(PaymentMethod.card, _d(amount), reference: reference);
PaymentInput _transfer(String amount, [String reference = 'SPEI 0042']) =>
    PaymentInput(PaymentMethod.transfer, _d(amount), reference: reference);

final Decimal _total = _d('252.40');

Map<String, Object> _applied(List<PaymentInput> payments) {
  final result = applyPayments(_total, payments);
  if (result is! PaymentsApplied) throw StateError('$result');
  return {
    'change': result.change.toStringAsFixed(2),
    'cashReceived': result.cashReceived.toStringAsFixed(2),
    'lines': [
      for (final l in result.lines)
        [
          l.line,
          l.method.apiValue,
          l.amount.toStringAsFixed(2),
          l.tendered.toStringAsFixed(2),
          l.change.toStringAsFixed(2),
        ],
    ],
  };
}

List<String> _quick(String remaining) => [
  for (final a in quickCashAmounts(_d(remaining))) a.toStringAsFixed(2),
];

void main() {
  group('applyPayments: ejemplos de design §9.1 (total 252.40)', () {
    test('tarjeta 200.00 + efectivo 100.00 → cambio 47.60, efectivo '
        'aplicado 52.40', () {
      expect(_applied([_card('200.00'), _cash('100.00')]), {
        'change': '47.60',
        'cashReceived': '100.00',
        'lines': [
          [1, 'card', '200.00', '200.00', '0.00'],
          [2, 'cash', '52.40', '100.00', '47.60'],
        ],
      });
    });

    test('tarjeta 260.00 + efectivo 10.00 → non_cash_overpayment', () {
      final result = applyPayments(_total, [_card('260.00'), _cash('10.00')]);
      expect(result, isA<NonCashOverpayment>());
      expect(applyPaymentsMessage(result), isNotNull);
    });

    test('efectivo 250.00 → insufficient_payment (faltan 2.40)', () {
      final result = applyPayments(_total, [_cash('250.00')]);
      expect(
        (result as InsufficientPayment).missing.toStringAsFixed(2),
        '2.40',
      );
      expect(applyPaymentsMessage(result), 'Faltan \$2.40');
    });

    test('tarjeta 252.40 + efectivo 20.00 → cash_not_needed', () {
      expect(
        applyPayments(_total, [_card('252.40'), _cash('20.00')]),
        isA<CashNotNeeded>(),
      );
    });

    test('transferencia 152.40 + tarjeta 100.00 → exacto, sin cambio', () {
      expect(_applied([_transfer('152.40'), _card('100.00')]), {
        'change': '0.00',
        'cashReceived': '0.00',
        'lines': [
          [1, 'transfer', '152.40', '152.40', '0.00'],
          [2, 'card', '100.00', '100.00', '0.00'],
        ],
      });
    });

    test('Σ aplicados = total en todos los casos válidos', () {
      for (final payments in [
        [_cash('300.00')],
        [_card('200.00'), _cash('100.00')],
        [_transfer('52.40'), _card('100.00'), _cash('500.00')],
      ]) {
        final result = applyPayments(_total, payments) as PaymentsApplied;
        expect(
          result.lines.fold(Decimal.zero, (acc, l) => acc + l.amount),
          _total,
        );
        expect(applyPaymentsMessage(result), isNull);
      }
    });
  });

  group('validatePaymentShape', () {
    test('acepta de 1 a 5 pagos con un solo efectivo', () {
      expect(validatePaymentShape([_cash('10')]), isNull);
      expect(
        validatePaymentShape([
          _cash('10'),
          _card('1'),
          _card('1', 'B-2'),
          _transfer('1'),
          _transfer('1', 'otra'),
        ]),
        isNull,
      );
    });

    test('sin pagos, 6 pagos o dos efectivos → validation_failed', () {
      for (final payments in [
        <PaymentInput>[],
        List.filled(6, _card('1')),
        [_cash('1'), _cash('2')],
      ]) {
        final problem = validatePaymentShape(payments)!;
        expect(problem.code, PaymentShapeCode.validationFailed);
        expect(problem.paymentLine, isNull);
      }
    });

    test('importe 0, efectivo con referencia, tarjeta o transferencia sin '
        'referencia → validation_failed con paymentLine', () {
      for (final (payments, line) in [
        ([_card('1'), _cash('0')], 2),
        ([PaymentInput(PaymentMethod.cash, _d('1'), reference: 'X')], 1),
        ([_cash('1'), PaymentInput(PaymentMethod.card, _d('1'))], 2),
        ([_card('1', 'con espacio')], 1),
        ([PaymentInput(PaymentMethod.transfer, _d('1'))], 1),
        ([_transfer('1', 'x' * 65)], 1),
      ]) {
        final problem = validatePaymentShape(payments)!;
        expect(problem.code, PaymentShapeCode.validationFailed);
        expect(problem.paymentLine, line);
      }
    });

    test('tarjeta con un número que pasa Luhn → card_data_not_allowed', () {
      final problem = validatePaymentShape([
        _cash('1'),
        _card('1', '4111111111111111'),
      ])!;
      expect(problem.code, PaymentShapeCode.cardDataNotAllowed);
      expect(problem.paymentLine, 2);
      // Una transferencia con 16 dígitos que pasan Luhn sí se acepta.
      expect(
        validatePaymentShape([_transfer('1', '4111111111111111')]),
        isNull,
      );
    });
  });

  group('isLikelyCardNumber (Luhn)', () {
    test('números de prueba de 13 a 19 dígitos que pasan Luhn', () {
      for (final pan in [
        '4111111111111111',
        '5555555555554444',
        '378282246310005',
        '4222222222222',
        '6011111111111117',
      ]) {
        expect(isLikelyCardNumber(pan), isTrue, reason: pan);
      }
    });

    test('Luhn inválido, longitud fuera de rango o no dígitos → false', () {
      for (final ref in [
        '4111111111111112',
        '411111111111',
        '41111111111111111111',
        '4111-1111-1111-1111',
        'AUT-123456',
        '123456',
      ]) {
        expect(isLikelyCardNumber(ref), isFalse, reason: ref);
      }
    });
  });

  group('quickCashAmounts (RF-76)', () {
    test('252.40 → 260, 300, 400, 500', () {
      expect(_quick('252.40'), ['260.00', '300.00', '400.00', '500.00']);
    });

    test('0.50 → 10, 50, 100, 200', () {
      expect(_quick('0.50'), ['10.00', '50.00', '100.00', '200.00']);
    });

    test('sin repetidos ni el faltante exacto', () {
      expect(_quick('260.00'), ['300.00', '400.00', '500.00', '1000.00']);
      expect(_quick('1000.00'), <String>[]);
      expect(_quick('999.99'), ['1000.00']);
    });

    test('sin faltante → vacío', () {
      expect(_quick('0'), <String>[]);
      expect(_quick('-5.00'), <String>[]);
    });
  });

  test('toJson del pago: efectivo sin referencia, importe con 2 decimales', () {
    expect(_cash('100').toJson(), {'method': 'cash', 'amount': '100.00'});
    expect(_card('200.5').toJson(), {
      'method': 'card',
      'amount': '200.50',
      'reference': 'AUT-123456',
    });
  });
}
