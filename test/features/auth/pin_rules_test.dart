import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/auth/domain/pin_rules.dart';

void main() {
  test('rechaza los mismos 20 PIN que la API', () {
    final expected = {
      for (var d = 0; d <= 9; d++) '$d' * 6,
      '012345', '123456', '234567', '345678', '456789', //
      '543210', '654321', '765432', '876543', '987654',
    };
    expect(weakPins, expected);
    for (final pin in expected) {
      expect(validatePin(pin), isNotNull, reason: pin);
    }
  });

  test('exige exactamente 6 dígitos', () {
    for (final pin in ['', '12345', '1234567', '12a456', ' 24681', '２４６８１０']) {
      expect(
        validatePin(pin),
        'El PIN debe tener exactamente 6 dígitos',
        reason: pin,
      );
    }
  });

  test('acepta PIN válidos, incluidos los que empiezan con cero', () {
    for (final pin in ['246810', '135790', '012346', '112233']) {
      expect(validatePin(pin), isNull, reason: pin);
    }
  });

  test('el PIN nuevo debe ser distinto del actual', () {
    expect(
      validateNewPin('246810', '246810'),
      'El PIN nuevo debe ser distinto del actual',
    );
    expect(validateNewPin('135790', '246810'), isNull);
    expect(validateNewPin('111111', '246810'), isNotNull);
  });
}
