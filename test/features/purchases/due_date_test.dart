import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/purchases/domain/due_date.dart';

void main() {
  test('addDays cruza meses, años y febrero bisiesto', () {
    expect(addDays('2026-12-20', 30), '2027-01-19');
    expect(addDays('2026-12-31', 15), '2027-01-15');
    expect(addDays('2028-02-28', 1), '2028-02-29');
    expect(addDays('2027-02-28', 1), '2027-03-01');
    expect(addDays('2027-01-15', 0), '2027-01-15');
    expect(() => addDays('15/01/2027', 1), throwsArgumentError);
  });

  test('dueDate: factura o, sin ella, la recepción, más los días (criterio '
      '26)', () {
    expect(
      dueDate(
        invoiceDate: '2026-12-20',
        receivedOn: '2026-12-29',
        creditDays: 30,
      ),
      '2027-01-19',
    );
    expect(
      dueDate(invoiceDate: null, receivedOn: '2026-12-31', creditDays: 15),
      '2027-01-15',
    );
  });

  test('localDate usa la fecha local con ceros', () {
    expect(localDate(DateTime(2027, 1, 5, 23, 59)), '2027-01-05');
    expect(localDate(DateTime(2026, 12, 31)), '2026-12-31');
  });
}
