import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';

void main() {
  group('parseMoneyInput (mismos casos que money.spec.ts)', () {
    for (final value in ['100', '99.9', '99.90', '9999999.99', '0.01']) {
      test('acepta "$value" (0 a 2 decimales)', () {
        expect(moneyPattern.hasMatch(value), isTrue);
        expect(parseMoneyInput(value), Decimal.parse(value));
      });
    }

    for (final value in [
      '0',
      '0.00',
      '-1.00',
      '10.001',
      'abc',
      '10000000.00',
      '01.00',
      '',
      '1.',
      '.50',
      '1e3',
    ]) {
      test('rechaza "$value"', () {
        expect(parseMoneyInput(value), isNull);
      });
    }

    test('" 1.00": la API lo rechaza; el campo recorta antes de validar', () {
      expect(moneyPattern.hasMatch(' 1.00'), isFalse);
      expect(parseMoneyInput(' 1.00 '), Decimal.parse('1.00'));
    });
  });

  group('formatMxn', () {
    test('agrupa miles y deja 2 decimales', () {
      expect(formatMxn(Decimal.parse('1234.5')), r'$1,234.50');
      expect(formatMxn(Decimal.parse('0.05')), r'$0.05');
      expect(formatMxn(Decimal.parse('9999999.99')), r'$9,999,999.99');
      expect(formatMxn(Decimal.parse('18.50')), r'$18.50');
      expect(formatMxn(Decimal.parse('100')), r'$100.00');
    });
  });

  group('moneyToJson', () {
    test('siempre 2 decimales', () {
      expect(moneyToJson(Decimal.parse('100')), '100.00');
      expect(moneyToJson(Decimal.parse('99.9')), '99.90');
      expect(moneyToJson(Decimal.parse('99.90')), '99.90');
    });
  });
}
