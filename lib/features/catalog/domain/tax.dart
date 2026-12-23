/// Perfiles de IVA y desglose de un precio con IVA incluido (design §5.1).
/// Misma regla que la API; la API sigue siendo la fuente de verdad.
library;

import 'package:decimal/decimal.dart';

enum TaxProfile {
  iva16('IVA_16', 'IVA 16 %', '0.16'),
  iva8('IVA_8', 'IVA 8 %', '0.08'),
  iva0('IVA_0', 'IVA 0 %', '0.00'),
  exento('EXENTO', 'Exento', '0.00');

  const TaxProfile(this.apiValue, this.label, this._rate);

  /// Valor en la API (`IVA_16`).
  final String apiValue;

  /// Texto para el usuario.
  final String label;

  final String _rate;

  /// Tasa como fracción (`0.16`).
  Decimal get rate => Decimal.parse(_rate);

  static TaxProfile fromApi(String value) => TaxProfile.values.firstWhere(
    (p) => p.apiValue == value,
    orElse: () => throw FormatException('Perfil de IVA desconocido: $value'),
  );
}

/// Base e IVA de [price] (IVA incluido, ya validado: > 0 y 2 decimales).
/// La base se redondea a centavos con la mitad hacia arriba y el IVA es la
/// diferencia, así que `base + tax == price` siempre.
({Decimal base, Decimal tax}) computeBreakdown(
  Decimal price,
  TaxProfile profile,
) {
  final rate = profile.rate;
  if (rate == Decimal.zero) return (base: price, tax: Decimal.zero);
  // Racional exacto: precio×100 / (1 + tasa). round() redondea la mitad lejos
  // de cero, que para importes positivos es hacia arriba.
  final q = price.shift(2) / (Decimal.one + rate);
  final base = Decimal.fromBigInt(q.round()).shift(-2);
  return (base: base, tax: price - base);
}
