import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

Decimal _d(String s) => Decimal.parse(s);

void main() {
  group('quantityProblem (casos de design §5.1)', () {
    test('pza (0): "5" y "5.0" se aceptan y salen "5"', () {
      for (final text in ['5', '5.0']) {
        expect(quantityProblem(text, 0), isNull, reason: text);
        final q = parseQuantityInput(text, 0)!;
        expect(q, isA<Decimal>());
        expect(quantityToJson(q, 0), '5');
      }
    });

    test('pza (0): "1.5" se rechaza por precisión', () {
      expect(quantityProblem('1.5', 0), 'Esta unidad no admite decimales');
      expect(parseQuantityInput('1.5', 0), isNull);
    });

    test('kg (3): "1.25", "1.250" y "1.2500" salen "1.250"', () {
      for (final text in ['1.25', '1.250', '1.2500']) {
        final q = parseQuantityInput(text, 3);
        expect(q, isNotNull, reason: text);
        expect(quantityToJson(q!, 3), '1.250');
      }
    });

    test('kg (3): "1.2505" se rechaza por precisión', () {
      expect(
        quantityProblem('1.2505', 3),
        'Esta unidad admite hasta 3 decimales',
      );
    });

    test('formato inválido: número con coma, signo, ceros a la izquierda', () {
      for (final text in ['abc', '-1', '01', '1,5', '', '1.', '.5']) {
        expect(
          quantityProblem(text, 3),
          'Escribe una cantidad con punto decimal, p. ej. 1.250',
          reason: text,
        );
      }
    });

    test('cero solo con allowZero', () {
      expect(quantityProblem('0', 0), 'La cantidad debe ser mayor que 0');
      expect(quantityProblem('0.000', 3), 'La cantidad debe ser mayor que 0');
      expect(quantityProblem('0', 0, allowZero: true), isNull);
      expect(parseQuantityInput('0', 3, allowZero: true), Decimal.zero);
    });

    test('máximo 9,999,999.999', () {
      expect(quantityProblem('9999999.999', 3), isNull);
      for (final text in ['10000000', '9999999.9991']) {
        expect(
          quantityProblem(text, 3),
          'La cantidad máxima es 9,999,999.999',
          reason: text,
        );
      }
    });

    test('recorta espacios (lector USB)', () {
      expect(parseQuantityInput(' 2 ', 0), _d('2'));
    });
  });

  group('formatQuantity', () {
    test('agrupa miles y usa la precisión de la unidad', () {
      expect(formatQuantity(_d('1250.5'), 3, symbol: 'kg'), '1,250.500 kg');
      expect(formatQuantity(_d('5'), 0, symbol: 'pza'), '5 pza');
      expect(formatQuantity(_d('-2'), 3, symbol: 'kg'), '-2.000 kg');
      expect(formatQuantity(_d('1234567'), 0), '1,234,567');
    });

    test('no redondea un valor con más decimales que la unidad', () {
      expect(formatQuantity(_d('1.5'), 0, symbol: 'pza'), '1.5 pza');
      expect(quantityToInput(_d('1.5'), 0), '1.5');
      expect(quantityToInput(_d('2.5'), 3), '2.500');
      expect(quantityToInput(_d('1250'), 3), '1250.000');
    });
  });

  group('costos', () {
    test('costPattern: hasta 4 decimales, de 0 a 9999999.9999', () {
      for (final text in ['0', '10.5714', '9999999.9999', '72']) {
        expect(costProblem(text), isNull, reason: text);
      }
      for (final text in ['10.57145', '-1', '01', 'abc', '10000000']) {
        expect(costProblem(text), isNotNull, reason: text);
      }
      expect(costToJson(parseCostInput('72')!), '72.0000');
    });

    test(r'costo unitario con 4 decimales y valores con 2', () {
      expect(formatUnitCost(_d('10.5714')), r'$10.5714');
      expect(formatUnitCost(_d('1250')), r'$1,250.0000');
      // 6 × 10.5714 = 63.4284 → $63.43 (sin double).
      expect(formatMxn(_d('6') * _d('10.5714')), r'$63.43');
      expect(formatMxn(_d('63.43')), r'$63.43');
      expect(formatUnitCost(_d('72')), r'$72.0000');
    });

    test('decimalOrNull: ausente o null → null', () {
      expect(decimalOrNull(null), isNull);
      expect(decimalOrNull('63.43'), isA<Decimal>());
    });
  });
}
