import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';

/// Casos compartidos con la API: `test/fixtures/sale_cases.json` es copia byte
/// a byte de `cobros_api/src/modules/sales/domain/sale-cases.json`.
final List<Map<String, dynamic>> _cases =
    ((jsonDecode(File('test/fixtures/sale_cases.json').readAsStringSync())
                as Map<String, dynamic>)['cases']
            as List<dynamic>)
        .cast<Map<String, dynamic>>();

Decimal _d(String value) => Decimal.parse(value);

DiscountInput? _discount(Object? json) => json == null
    ? null
    : DiscountInput(
        DiscountType.fromApi((json as Map<String, dynamic>)['type'] as String),
        _d(json['value'] as String),
      );

CalcResult _calc(Map<String, dynamic> c) => calculateSale(
  limitPercent: _d(c['limitPercent'] as String),
  globalDiscount: _discount(c['globalDiscount']),
  lines: [
    for (final (i, l) in (c['lines'] as List<dynamic>).indexed)
      CalcLineInput(
        line: i + 1,
        unitPrice: _d((l as Map<String, dynamic>)['unitPrice'] as String),
        quantity: _d(l['quantity'] as String),
        taxProfile: TaxProfile.fromApi(l['taxProfile'] as String),
        discount: _discount(l['discount']),
      ),
  ],
);

CalcOk _ok(CalcResult result) => switch (result) {
  CalcOk() => result,
  CalcFailed(:final problem, :final message) => throw StateError(
    '$problem: $message',
  ),
};

String _s(Decimal value) => value.toStringAsFixed(2);

Map<String, dynamic> _expectedOf(CalcOk r) => {
  'lines': [
    for (final l in r.lines)
      {
        'gross': _s(l.gross),
        'lineDiscount': _s(l.lineDiscountAmount),
        'net': _s(l.net),
        'globalShare': _s(l.globalShare),
        'total': _s(l.total),
        'base': _s(l.base),
        'tax': _s(l.tax),
      },
  ],
  'subtotal': _s(r.subtotal),
  'globalDiscount': _s(r.globalDiscountAmount),
  'discountTotal': _s(r.discountTotal),
  'taxTotal': _s(r.taxTotal),
  'total': _s(r.total),
  'taxDetails': [
    for (final t in r.taxDetails)
      {
        'taxProfile': t.taxProfile.apiValue,
        'base': _s(t.base),
        'tax': _s(t.tax),
      },
  ],
  'maxDiscountPercent': _s(r.maxDiscountPercent),
  'requiresAuthorization': r.requiresAuthorization,
};

void _expectAuthorizationImpliesDiscount(CalcResult result) {
  if (result is CalcOk && result.requiresAuthorization) {
    expect(result.discountTotal > Decimal.zero, isTrue);
  }
}

/// Una partida IVA_16 de [gross] × 1 con porcentajes y límite 10 %.
CalcResult _single(String gross, String? linePercent, String? globalPercent) =>
    calculateSale(
      limitPercent: _d('10.00'),
      lines: [
        CalcLineInput(
          line: 1,
          unitPrice: _d(gross),
          quantity: _d('1'),
          taxProfile: TaxProfile.iva16,
          discount: linePercent == null
              ? null
              : DiscountInput(DiscountType.percent, _d(linePercent)),
        ),
      ],
      globalDiscount: globalPercent == null
          ? null
          : DiscountInput(DiscountType.percent, _d(globalPercent)),
    );

CalcLineInput _line(
  String unitPrice, {
  int line = 1,
  String quantity = '1',
  TaxProfile taxProfile = TaxProfile.iva16,
  DiscountInput? discount,
}) => CalcLineInput(
  line: line,
  unitPrice: _d(unitPrice),
  quantity: _d(quantity),
  taxProfile: taxProfile,
  discount: discount,
);

void main() {
  group('casos A a L de sale_cases.json (design §3.3)', () {
    test('el archivo trae los doce casos', () {
      expect(_cases.map((c) => c['name']), [
        'A',
        'B',
        'C',
        'D',
        'E',
        'F',
        'G',
        'H',
        'I',
        'J',
        'K',
        'L',
      ]);
    });

    for (final c in _cases) {
      test('caso ${c['name']}: todas las cadenas de expected', () {
        final result = _ok(_calc(c));
        expect(_expectedOf(result), c['expected']);
        _expectAuthorizationImpliesDiscount(result);
        final sumBaseTax = result.taxDetails.fold(
          Decimal.zero,
          (acc, t) => acc + t.base + t.tax,
        );
        expect(sumBaseTax, result.total);
        expect(result.subtotal - result.discountTotal, result.total);
      });
    }

    test('A, D, G y L exigen autorización; B, C, E, F, H, I, J y K no', () {
      final byName = {for (final c in _cases) c['name']: _ok(_calc(c))};
      for (final name in ['A', 'D', 'G', 'L']) {
        expect(byName[name]!.requiresAuthorization, isTrue, reason: name);
      }
      for (final name in ['B', 'C', 'E', 'F', 'H', 'I', 'J', 'K']) {
        expect(byName[name]!.requiresAuthorization, isFalse, reason: name);
      }
    });

    test('exceedsLimit por partida: I (false, false), D (true), K (false)', () {
      List<bool> exceeds(String name) =>
          _ok(_calc(_cases.firstWhere((c) => c['name'] == name))).lines
              .map((l) => l.exceedsLimit)
              .toList();
      expect(exceeds('I'), [false, false]);
      expect(exceeds('D'), [true]);
      expect(exceeds('K'), [false]);
    });
  });

  group('límite de descuento (design §3.2 paso 9)', () {
    test('K con global: 0.04 × 1 y global 11 % guarda 0.00 y no exige '
        'autorización', () {
      final result = _ok(_single('0.04', null, '11'));
      expect(_s(result.discountTotal), '0.00');
      expect(result.requiresAuthorization, isFalse);
    });

    test('K en kg: 10.00 × 0.004 con partida 12 % guarda 0.00', () {
      final result = _ok(
        calculateSale(
          limitPercent: _d('10.00'),
          lines: [
            _line(
              '10.00',
              quantity: '0.004',
              discount: DiscountInput(DiscountType.percent, _d('12')),
            ),
          ],
        ),
      );
      expect(_s(result.lines.single.gross), '0.04');
      expect(_s(result.discountTotal), '0.00');
      expect(result.requiresAuthorization, isFalse);
    });

    test('L: el límite en monto no se redondea (10.00 sobre 99.95 → true)', () {
      final result = _ok(
        calculateSale(
          limitPercent: _d('10.00'),
          lines: [
            _line(
              '99.95',
              discount: DiscountInput(DiscountType.amount, _d('10.00')),
            ),
          ],
        ),
      );
      expect(result.requiresAuthorization, isTrue);
      expect(result.lines.single.exceedsLimit, isTrue);
    });

    test('barrido 0.01 a 20.00: ninguna división entera del 10 % entre '
        'partida y global exige autorización', () {
      for (var cents = 1; cents <= 2000; cents++) {
        final gross = Decimal.fromInt(cents).shift(-2).toStringAsFixed(2);
        for (var linePart = 0; linePart <= 10; linePart++) {
          final globalPart = 10 - linePart;
          final result = _single(
            gross,
            linePart == 0 ? null : '$linePart',
            globalPart == 0 ? null : '$globalPart',
          );
          final ok = _ok(result);
          if (ok.requiresAuthorization) {
            fail('$gross $linePart+$globalPart: exige autorización');
          }
        }
      }
    });

    test('barrido con 10.01 % de partida: requiresAuthorization = descuento '
        'guardado > 0 (falso de 0.01 a 0.04)', () {
      for (var cents = 1; cents <= 2000; cents++) {
        final gross = Decimal.fromInt(cents).shift(-2).toStringAsFixed(2);
        final result = _ok(_single(gross, '10.01', null));
        final saved = result.discountTotal > Decimal.zero;
        expect(result.requiresAuthorization, saved, reason: gross);
        expect(saved, cents >= 5, reason: gross);
        _expectAuthorizationImpliesDiscount(result);
      }
    });
  });

  group('errores', () {
    test('invalid_discount: monto de partida mayor que el bruto (con su '
        'line)', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line('10.00'),
          _line(
            '5.00',
            line: 2,
            discount: DiscountInput(DiscountType.amount, _d('5.01')),
          ),
        ],
      );
      expect(result, isA<CalcFailed>());
      final failed = result as CalcFailed;
      expect(failed.problem, CalcProblem.invalidDiscount);
      expect(failed.line, 2);
    });

    test('invalid_discount: porcentaje fuera de (0, 100]', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line(
            '10.00',
            discount: DiscountInput(DiscountType.percent, _d('100.01')),
          ),
        ],
      ) as CalcFailed;
      expect(result.problem, CalcProblem.invalidDiscount);
      expect(result.line, 1);
    });

    test('invalid_discount: global mayor que la suma de netos, sin line', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line(
            '10.00',
            discount: DiscountInput(DiscountType.amount, _d('4.00')),
          ),
        ],
        globalDiscount: DiscountInput(DiscountType.amount, _d('6.01')),
      ) as CalcFailed;
      expect(result.problem, CalcProblem.invalidDiscount);
      expect(result.line, isNull);
    });

    test('invalid_discount: global con suma de netos 0', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line(
            '10.00',
            discount: DiscountInput(DiscountType.percent, _d('100')),
          ),
        ],
        globalDiscount: DiscountInput(DiscountType.percent, _d('5')),
      ) as CalcFailed;
      expect(result.problem, CalcProblem.invalidDiscount);
    });

    test('invalid_sale_total: total 0 con descuento del 100 %', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line(
            '10.00',
            discount: DiscountInput(DiscountType.percent, _d('100')),
          ),
        ],
      ) as CalcFailed;
      expect(result.problem, CalcProblem.invalidSaleTotal);
      expect(result.message, 'El total de la venta debe ser mayor que cero');
    });

    test('invalid_sale_total: subtotal 9999999.99 × 9999999.999 con 100 % '
        '(se comprueba primero)', () {
      final result = calculateSale(
        limitPercent: _d('10'),
        lines: [
          _line(
            '9999999.99',
            quantity: '9999999.999',
            discount: DiscountInput(DiscountType.percent, _d('100')),
          ),
        ],
      ) as CalcFailed;
      expect(result.problem, CalcProblem.invalidSaleTotal);
      expect(
        result.message,
        'El importe de la venta supera el máximo permitido',
      );
    });

    test('invalid_sale_total: total mayor que 9999999.99; el máximo sí', () {
      expect(
        calculateSale(
          limitPercent: _d('10'),
          lines: [_line('5000000.00', quantity: '2')],
        ),
        isA<CalcFailed>(),
      );
      final max = _ok(
        calculateSale(
          limitPercent: _d('10'),
          lines: [_line('9999999.99', taxProfile: TaxProfile.exento)],
        ),
      );
      expect(_s(max.total), '9999999.99');
    });
  });

  test('calculateCart numera las partidas en orden', () {
    final cart = Cart(
      lines: [
        CartLine(
          variantId: 'v-1',
          sku: 'A',
          productName: 'A',
          variantName: 'Única',
          unitSymbol: 'pza',
          precision: 0,
          allowsFraction: false,
          unitPrice: _d('116.00'),
          taxProfile: TaxProfile.iva16,
          knownOnHand: _d('10'),
          quantity: _d('2'),
          discount: DiscountInput(DiscountType.percent, _d('10')),
        ),
      ],
      globalDiscount: DiscountInput(DiscountType.percent, _d('5')),
    );
    final result = _ok(calculateCart(cart, _d('10.00')));
    expect(result.lines.single.line, 1);
    expect(_s(result.total), '198.36');
  });
}
