import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/pos/domain/client_instant.dart';

final RegExp _instant = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$',
);

void main() {
  test('trunca los microsegundos a milisegundos en UTC', () {
    final value = clientInstant(
      DateTime.utc(2026, 12, 28, 19, 0, 53, 584, 776),
    );
    expect(value, '2026-12-28T19:00:53.584Z');
    expect(_instant.hasMatch(value), isTrue);
  });

  test('una hora local se convierte a UTC', () {
    final local = DateTime(2026, 12, 28, 13, 0, 53, 584, 999);
    final value = clientInstant(local);
    expect(_instant.hasMatch(value), isTrue);
    expect(
      DateTime.parse(value),
      DateTime.fromMillisecondsSinceEpoch(
        local.millisecondsSinceEpoch,
        isUtc: true,
      ),
    );
  });

  test('sin milisegundos también lleva 3 decimales', () {
    expect(clientInstant(DateTime.utc(2026)), '2026-01-01T00:00:00.000Z');
    expect(_instant.hasMatch(clientInstant(DateTime.now())), isTrue);
  });
}
