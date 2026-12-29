/// Captura de importes de caja que admiten 0 (design §16.2). Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';

/// Fondo inicial o efectivo contado: [moneyPattern] tras `trim`, admite 0.
/// "0" y "0.00" → 0; "-1", "1.234", "" y "abc" → null.
Decimal? parseCashAmount(String text) {
  final value = text.trim();
  return moneyPattern.hasMatch(value) ? Decimal.parse(value) : null;
}
