import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';

/// Tabla de design §5.1: misma que `tax.spec.ts` de la API.
const _rows = [
  (TaxProfile.iva16, '116.00', '100.00', '16.00'),
  (TaxProfile.iva16, '99.90', '86.12', '13.78'),
  (TaxProfile.iva16, '10.00', '8.62', '1.38'),
  (TaxProfile.iva16, '1.00', '0.86', '0.14'),
  (TaxProfile.iva16, '0.05', '0.04', '0.01'),
  (TaxProfile.iva16, '0.01', '0.01', '0.00'),
  (TaxProfile.iva16, '9999999.99', '8620689.65', '1379310.34'),
  (TaxProfile.iva8, '108.00', '100.00', '8.00'),
  (TaxProfile.iva8, '99.90', '92.50', '7.40'),
  (TaxProfile.iva8, '10.00', '9.26', '0.74'),
  (TaxProfile.iva8, '33.33', '30.86', '2.47'),
  (TaxProfile.iva8, '0.05', '0.05', '0.00'),
  (TaxProfile.iva0, '99.90', '99.90', '0.00'),
  (TaxProfile.exento, '99.90', '99.90', '0.00'),
];

void main() {
  test('la tabla tiene las 14 filas del diseño', () {
    expect(_rows, hasLength(14));
  });

  for (final (profile, price, base, tax) in _rows) {
    test('${profile.apiValue} $price → base $base, IVA $tax', () {
      final amount = Decimal.parse(price);
      final result = computeBreakdown(amount, profile);

      expect(result.base, Decimal.parse(base));
      expect(result.tax, Decimal.parse(tax));
      expect(result.base.toStringAsFixed(2), base);
      expect(result.tax.toStringAsFixed(2), tax);
      expect(result.base + result.tax, amount);
    });
  }

  test('perfiles con su valor de API y su tasa', () {
    expect(TaxProfile.fromApi('IVA_16'), TaxProfile.iva16);
    expect(TaxProfile.fromApi('EXENTO'), TaxProfile.exento);
    expect(TaxProfile.iva16.rate, Decimal.parse('0.16'));
    expect(TaxProfile.iva8.rate, Decimal.parse('0.08'));
    expect(TaxProfile.iva0.rate, Decimal.zero);
    expect(TaxProfile.exento.rate, Decimal.zero);
    expect(() => TaxProfile.fromApi('IEPS'), throwsFormatException);
  });
}
