/// Importes en pesos: entrada, formato y JSON. Dart puro y siempre con
/// [Decimal], nunca `double`.
library;

import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

/// Misma expresión que la API (`MONEY_PATTERN`): 0, 1 o 2 decimales, sin
/// ceros a la izquierda y hasta 7 dígitos enteros (≤ 9 999 999.99).
final RegExp moneyPattern = RegExp(r'^(0|[1-9][0-9]{0,6})(\.[0-9]{1,2})?$');

/// Ayuda que muestran los campos de precio.
const String moneyInputHint =
    'Usa punto decimal y hasta 2 decimales, p. ej. 99.90';

final NumberFormat _wholeFormat = NumberFormat('#,##0', 'es_MX');
final String _decimalSeparator = NumberFormat.decimalPattern('es_MX')
    .symbols
    .DECIMAL_SEP;

/// El importe capturado si cumple [moneyPattern] (tras `trim`) y es mayor
/// que 0; si no, `null`.
Decimal? parseMoneyInput(String text) {
  final value = text.trim();
  if (!moneyPattern.hasMatch(value)) return null;
  final amount = Decimal.parse(value);
  return amount > Decimal.zero ? amount : null;
}

/// `$1,234.50`. La parte entera se agrupa con `intl` (cabe en un `int`); los
/// decimales salen del texto del [Decimal], sin pasar por `double`. [scale]
/// es el número de decimales (4 para costos unitarios: `$10.5714`).
String formatMxn(Decimal value, {int scale = 2}) {
  final text = groupDecimalText(
    value.round(scale: scale).toStringAsFixed(scale),
  );
  return text.startsWith('-') ? '-\$${text.substring(1)}' : '\$$text';
}

/// Agrupa los miles de un número ya en texto (`"-1250.500"` →
/// `"-1,250.500"`); los decimales se copian tal cual.
String groupDecimalText(String text) {
  final negative = text.startsWith('-');
  final digits = negative ? text.substring(1) : text;
  final dot = digits.indexOf('.');
  final wholeText = dot < 0 ? digits : digits.substring(0, dot);
  final whole = _wholeFormat.format(int.parse(wholeText));
  final fraction = dot < 0
      ? ''
      : '$_decimalSeparator${digits.substring(dot + 1)}';
  return '${negative ? '-' : ''}$whole$fraction';
}

/// Importe para la API: siempre 2 decimales (`"99.90"`).
String moneyToJson(Decimal value) => value.toStringAsFixed(2);

/// Lee un importe de la API (`"99.90"`).
Decimal moneyFromJson(Object? value) => Decimal.parse(value as String);
