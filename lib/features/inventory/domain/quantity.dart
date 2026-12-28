/// Cantidades y costos del inventario: validación, parseo, JSON y formato.
/// Dart puro y siempre con [Decimal], nunca `double` (design §14.2).
library;

import 'dart:math' as math;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';

/// Misma expresión que la API (`QUANTITY_PATTERN`): sin signo ni ceros a la
/// izquierda, hasta 7 dígitos enteros y hasta 6 decimales de sintaxis (la
/// precisión de la unidad se valida aparte).
final RegExp quantityPattern = RegExp(r'^(0|[1-9][0-9]{0,6})(\.[0-9]{1,6})?$');

/// Misma expresión que la API (`COST_PATTERN`): de 0 a 9 999 999.9999.
final RegExp costPattern = RegExp(r'^(0|[1-9][0-9]{0,6})(\.[0-9]{1,4})?$');

/// Cantidad máxima que acepta la API.
final Decimal maxQuantity = Decimal.parse('9999999.999');

/// Decimales de los costos unitarios.
const int costScale = 4;

final RegExp _unsignedNumber = RegExp(r'^[0-9]+(\.[0-9]+)?$');

const String quantityFormatMessage =
    'Escribe una cantidad con punto decimal, p. ej. 1.250';
const String quantityPositiveMessage = 'La cantidad debe ser mayor que 0';
const String quantityMaxMessage = 'La cantidad máxima es 9,999,999.999';
const String costFormatMessage =
    'Escribe un costo con punto decimal y hasta 4 decimales, p. ej. 10.5000';

/// Mensaje de precisión para una unidad con [precision] decimales.
String precisionMessage(int precision) => precision == 0
    ? 'Esta unidad no admite decimales'
    : 'Esta unidad admite hasta $precision decimales';

/// `null` si [text] (tras `trim`) es una cantidad válida para una unidad con
/// [precision] decimales; si no, el mensaje. La precisión se mide sin ceros a
/// la derecha (`"1.250"` tiene 2), igual que la API.
String? quantityProblem(String text, int precision, {bool allowZero = false}) {
  final value = text.trim();
  if (!_unsignedNumber.hasMatch(value)) return quantityFormatMessage;
  final q = Decimal.parse(value);
  if (q > maxQuantity) return quantityMaxMessage;
  if (!quantityPattern.hasMatch(value) && q.scale <= 6) {
    return quantityFormatMessage;
  }
  if (!allowZero && q == Decimal.zero) return quantityPositiveMessage;
  if (q.scale > precision) return precisionMessage(precision);
  return null;
}

/// La cantidad capturada si [quantityProblem] no encuentra problema.
Decimal? parseQuantityInput(
  String text,
  int precision, {
  bool allowZero = false,
}) => quantityProblem(text, precision, allowZero: allowZero) == null
    ? Decimal.parse(text.trim())
    : null;

/// Cantidad para la API, con la precisión de la unidad (`"1.250"`, `"5"`).
String quantityToJson(Decimal q, int precision) => q.toStringAsFixed(precision);

/// Lee una cantidad, costo o importe de la API (siempre texto).
Decimal quantityFromJson(Object? value) => Decimal.parse(value as String);

/// Igual que [quantityFromJson], pero `null` si la clave falta o es `null`.
Decimal? decimalOrNull(Object? value) =>
    value == null ? null : Decimal.parse(value as String);

/// Decimales con los que se muestra [q]: la precisión de la unidad o más, si
/// el valor guardado tiene más (no se redondea).
int _displayScale(Decimal q, int precision) => math.max(precision, q.scale);

/// `1,250.500 kg`, `5 pza`, `-2.000 kg`; `1.5 pza` si la unidad bajó su
/// precisión después de guardar el valor. Es la única función que muestra
/// cantidades.
String formatQuantity(Decimal q, int precision, {String? symbol}) {
  final text = groupDecimalText(q.toStringAsFixed(_displayScale(q, precision)));
  return symbol == null ? text : '$text $symbol';
}

/// Texto editable de una cantidad guardada (sin agrupar miles y sin
/// redondear): `1.5` en `pza`, `2.500` en `kg`.
String quantityToInput(Decimal q, int precision) =>
    q.toStringAsFixed(_displayScale(q, precision));

/// `null` si [text] (tras `trim`) es un costo válido; si no, el mensaje.
String? costProblem(String text) =>
    costPattern.hasMatch(text.trim()) ? null : costFormatMessage;

/// El costo capturado si cumple [costPattern].
Decimal? parseCostInput(String text) =>
    costProblem(text) == null ? Decimal.parse(text.trim()) : null;

/// Costo para la API: siempre 4 decimales (`"10.5000"`).
String costToJson(Decimal value) => value.toStringAsFixed(costScale);

/// Costo unitario o promedio: `$10.5714`.
String formatUnitCost(Decimal value) => formatMxn(value, scale: costScale);
