import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/cash/domain/cash_input.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';

void main() {
  test('admite 0 y montos con hasta 2 decimales', () {
    expect(parseCashAmount('0'), Decimal.zero);
    expect(parseCashAmount('0.00'), Decimal.zero);
    expect(parseCashAmount(' 500 '), Decimal.fromInt(500));
    expect(parseCashAmount('9999999.99'), Decimal.parse('9999999.99'));
    expect(parseCashAmount('350.5'), Decimal.parse('350.50'));
  });

  test('rechaza negativos, 3 decimales, vacío, texto, ceros a la izquierda y '
      'más de 7 enteros', () {
    for (final text in ['-1', '1.234', '', 'abc', '00', '10000000', '1,000']) {
      expect(parseCashAmount(text), isNull, reason: text);
    }
  });

  test('parseMoneyInput sigue exigiendo un importe mayor que 0', () {
    expect(parseMoneyInput('0'), isNull);
    expect(parseMoneyInput('0.00'), isNull);
  });
}
