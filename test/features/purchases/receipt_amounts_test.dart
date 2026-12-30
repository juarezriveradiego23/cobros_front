import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';
import 'package:cobros_front/features/purchases/domain/receipt_amounts.dart';

final List<Map<String, dynamic>> _receipts =
    ((jsonDecode(File('test/fixtures/purchase_cases.json').readAsStringSync())
                as Map<String, dynamic>)['receipts']
            as List<dynamic>)
        .cast<Map<String, dynamic>>();

Decimal _d(String value) => Decimal.parse(value);

/// La partida de la orden como queda guardada (S y D de la calculadora). Una
/// partida fija evita `invalid_purchase_total` con bonificaciones.
ReceiptLineInput _orderLine(
  Decimal quantity,
  Decimal unitCost,
  TaxProfile taxProfile,
  DiscountInput? discount,
) {
  final result = calculatePurchase([
    PurchaseLineInput(
      line: 1,
      quantity: quantity,
      unitCost: unitCost,
      taxProfile: taxProfile,
      discount: discount,
    ),
    PurchaseLineInput(
      line: 2,
      quantity: Decimal.one,
      unitCost: Decimal.one,
      taxProfile: TaxProfile.iva16,
    ),
  ]);
  if (result is! PurchaseCalcOk) throw StateError('$result');
  return ReceiptLineInput(
    quantity: quantity,
    unitCost: unitCost,
    taxProfile: taxProfile,
    discount: discount,
    grossAmount: result.lines.first.grossAmount,
    discountAmount: result.lines.first.discountAmount,
  );
}

ReceiptLineInput _caseLine(Map<String, dynamic> json) {
  final discount = json['discount'] as Map<String, dynamic>?;
  return _orderLine(
    _d(json['quantity'] as String),
    _d(json['unitCost'] as String),
    TaxProfile.fromApi(json['taxProfile'] as String),
    discount == null
        ? null
        : DiscountInput(
            DiscountType.fromApi(discount['type'] as String),
            _d(discount['value'] as String),
          ),
  );
}

String _m(Decimal value) => value.toStringAsFixed(2);

void main() {
  test('el JSON trae P-E, P-F y P-H', () {
    expect(_receipts.map((c) => c['name']), ['P-E', 'P-F', 'P-H']);
  });

  for (final c in _receipts) {
    test('caso ${c['name']}', () {
      final line = _caseLine(c['line'] as Map<String, dynamic>);
      var before = Decimal.zero;
      final actual = <Map<String, String>>[];
      for (final q in (c['received'] as List<dynamic>).cast<String>()) {
        final r = receiptAmounts(line, before, _d(q));
        actual.add({
          'gross': _m(r.grossAmount),
          'discount': _m(r.discountAmount),
          'net': _m(r.netAmount),
          'tax': _m(r.taxAmount),
          'total': _m(r.totalAmount),
        });
        before += _d(q);
      }
      expect(actual, c['expected']);
    });
  }

  test('fuera de rango lanza ArgumentError', () {
    final line = _orderLine(_d('3'), _d('10'), TaxProfile.iva16, null);
    expect(
      () => receiptAmounts(line, Decimal.zero, Decimal.zero),
      throwsArgumentError,
    );
    expect(() => receiptAmounts(line, _d('2'), _d('2')), throwsArgumentError);
  });

  test('secuencias aleatorias: importes ≥ 0 y la última completa S y D', () {
    final random = Random(20261229);
    for (var n = 0; n < 200; n++) {
      final quantity = Decimal.fromInt(1 + random.nextInt(20));
      // De 0.0100 a 99.9999: S ≥ 0.01, así que el monto de 0.01 es válido.
      final unitCost = Decimal.fromInt(100 + random.nextInt(999900)).shift(-4);
      final profile = TaxProfile.values[random.nextInt(4)];
      final DiscountInput? discount = switch (random.nextInt(3)) {
        0 => null,
        1 => DiscountInput(
          DiscountType.percent,
          Decimal.fromInt(1 + random.nextInt(100)),
        ),
        _ => DiscountInput(DiscountType.amount, Decimal.parse('0.01')),
      };
      final line = _orderLine(quantity, unitCost, profile, discount);
      var before = Decimal.zero;
      var gross = Decimal.zero;
      var disc = Decimal.zero;
      while (before < quantity) {
        final left = (quantity - before).toBigInt().toInt();
        final q = Decimal.fromInt(1 + random.nextInt(left));
        final r = receiptAmounts(line, before, q);
        expect(r.grossAmount >= Decimal.zero, isTrue);
        expect(r.discountAmount >= Decimal.zero, isTrue);
        expect(r.netAmount >= Decimal.zero, isTrue);
        gross += r.grossAmount;
        disc += r.discountAmount;
        before += q;
      }
      expect(gross, line.grossAmount);
      expect(disc, line.discountAmount);
    }
  });
}
