import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';

/// Casos compartidos con la API: `test/fixtures/purchase_cases.json` es copia
/// byte a byte de `cobros_api/src/modules/purchases/domain/purchase-cases.json`.
const String _fixture = 'test/fixtures/purchase_cases.json';
const String _apiCopy =
    '../cobros_api/src/modules/purchases/domain/purchase-cases.json';

final Map<String, dynamic> _json =
    jsonDecode(File(_fixture).readAsStringSync()) as Map<String, dynamic>;

final List<Map<String, dynamic>> _orders = (_json['orders'] as List<dynamic>)
    .cast<Map<String, dynamic>>();

Decimal _d(String value) => Decimal.parse(value);

DiscountInput? _discount(Object? json) => json == null
    ? null
    : DiscountInput(
        DiscountType.fromApi((json as Map<String, dynamic>)['type'] as String),
        _d(json['value'] as String),
      );

PurchaseCalc _calc(List<dynamic> lines) => calculatePurchase([
  for (final (i, l) in lines.indexed)
    PurchaseLineInput(
      line: i + 1,
      quantity: _d((l as Map<String, dynamic>)['quantity'] as String),
      unitCost: _d(l['unitCost'] as String),
      taxProfile: TaxProfile.fromApi(l['taxProfile'] as String),
      discount: _discount(l['discount']),
    ),
]);

String _m(Decimal value) => value.toStringAsFixed(2);
String _c(Decimal value) => value.toStringAsFixed(4);

Map<String, dynamic> _expectedOf(PurchaseCalcOk r) => {
  'lines': [
    for (final l in r.lines)
      {
        'gross': _m(l.grossAmount),
        'discount': _m(l.discountAmount),
        'net': _m(l.netAmount),
        'tax': _m(l.taxAmount),
        'total': _m(l.totalAmount),
        'inventoryUnitCost': _c(l.inventoryUnitCost),
      },
  ],
  'subtotal': _m(r.subtotal),
  'discountTotal': _m(r.discountTotal),
  'taxTotal': _m(r.taxTotal),
  'total': _m(r.total),
  'taxDetails': [
    for (final t in r.taxDetails)
      {
        'taxProfile': t.taxProfile.apiValue,
        'base': _m(t.base),
        'tax': _m(t.tax),
      },
  ],
};

void main() {
  test('el JSON trae la versión 1 y los casos P-A a P-J', () {
    expect(_json['version'], 1);
    expect(_orders.map((c) => c['name']), [
      'P-A',
      'P-B',
      'P-C',
      'P-D',
      'P-G',
      'P-I',
      'P-I-descuento',
      'P-J',
      'P-J-monto',
    ]);
  });

  test(
    'la copia es idéntica byte a byte a la de la API',
    () {
      expect(
        File(_fixture).readAsBytesSync(),
        File(_apiCopy).readAsBytesSync(),
      );
    },
    skip: File(_apiCopy).existsSync()
        ? false
        : 'No está $_apiCopy (cobros_api junto a cobros_front); se omite la '
              'comparación',
  );

  for (final c in _orders) {
    test('caso ${c['name']}', () {
      final result = _calc(c['lines'] as List<dynamic>);
      final error = c['expectedError'] as String?;
      if (error == null) {
        expect(result, isA<PurchaseCalcOk>());
        expect(_expectedOf(result as PurchaseCalcOk), c['expected']);
        return;
      }
      expect(result, isA<PurchaseCalcFailed>());
      final failed = result as PurchaseCalcFailed;
      expect(failed.problem.apiValue, error);
      expect(failed.line, c['expectedErrorLine']);
      expect(failed.message, isNotEmpty);
    });
  }

  test('sin descuento u = c y subtotal − descuento + IVA = total', () {
    final r = _calc([
      {'quantity': '3', 'unitCost': '12.3456', 'taxProfile': 'IVA_16'},
      {
        'quantity': '0.750',
        'unitCost': '99.9999',
        'taxProfile': 'IVA_8',
        'discount': {'type': 'percent', 'value': '12.5'},
      },
    ]) as PurchaseCalcOk;
    expect(_c(r.lines.first.inventoryUnitCost), '12.3456');
    expect(r.subtotal - r.discountTotal + r.taxTotal, r.total);
  });

  test('mensajes con la partida, como la API', () {
    final percent = _calc([
      {'quantity': '1', 'unitCost': '10.0000', 'taxProfile': 'IVA_16'},
      {
        'quantity': '1',
        'unitCost': '10.0000',
        'taxProfile': 'IVA_16',
        'discount': {'type': 'percent', 'value': '100.01'},
      },
    ]) as PurchaseCalcFailed;
    expect(percent.line, 2);
    expect(
      percent.message,
      'El descuento de la partida 2 debe ser mayor que 0 % y a lo sumo 100 %',
    );
    final total = _calc([
      for (var i = 0; i < 2; i++)
        {'quantity': '1', 'unitCost': '5000000.0000', 'taxProfile': 'EXENTO'},
    ]) as PurchaseCalcFailed;
    expect(total.problem, PurchaseCalcProblem.purchaseAmountOutOfRange);
    expect(total.line, isNull);
    expect(total.message, purchaseTotalTooLarge);
  });
}
