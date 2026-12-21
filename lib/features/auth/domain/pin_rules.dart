/// Las mismas reglas que `PinPolicy` de la API, para validar antes de enviar.
/// Dart puro.
library;

final RegExp _pinPattern = RegExp(r'^\d{6}$');

const String _digits = '0123456789';

/// Los 20 PIN que la API rechaza: seis dígitos iguales y las secuencias
/// consecutivas ascendentes y descendentes.
final Set<String> weakPins = {
  for (final d in _digits.split('')) d * 6,
  for (var start = 0; start <= 4; start++) ...[
    _digits.substring(start, start + 6),
    _digits.substring(start, start + 6).split('').reversed.join(),
  ],
};

/// `null` si el PIN cumple la política; si no, el motivo.
String? validatePin(String pin) {
  if (!_pinPattern.hasMatch(pin)) {
    return 'El PIN debe tener exactamente 6 dígitos';
  }
  if (weakPins.contains(pin)) {
    return 'El PIN no puede ser seis dígitos iguales ni una secuencia '
        'consecutiva';
  }
  return null;
}

/// Como [validatePin] y además distinto del actual.
String? validateNewPin(String newPin, String currentPin) {
  final problem = validatePin(newPin);
  if (problem != null) return problem;
  if (newPin == currentPin) return 'El PIN nuevo debe ser distinto del actual';
  return null;
}
