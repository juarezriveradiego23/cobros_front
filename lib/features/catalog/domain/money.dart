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
/// decimales salen del texto del [Decimal], sin pasar por `double`.
String formatMxn(Decimal value) {
  final text = value.round(scale: 2).toStringAsFixed(2);
  final negative = text.startsWith('-');
  final digits = negative ? text.substring(1) : text;
  final dot = digits.indexOf('.');
  final whole = _wholeFormat.format(int.parse(digits.substring(0, dot)));
  return '${negative ? '-' : ''}\$$whole$_decimalSeparator'
      '${digits.substring(dot + 1)}';
}

/// Importe para la API: siempre 2 decimales (`"99.90"`).
String moneyToJson(Decimal value) => value.toStringAsFixed(2);

/// Lee un importe de la API (`"99.90"`).
Decimal moneyFromJson(Object? value) => Decimal.parse(value as String);
