/// Respuesta de aplicar un ajuste, enviar o recibir una transferencia.
/// Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

class MovementView {
  const MovementView({
    required this.id,
    required this.variantId,
    required this.warehouseId,
    required this.sequence,
    required this.type,
    required this.quantity,
    required this.onHandAfter,
    this.line,
    this.unitCost,
    this.averageCostAfter,
  });

  factory MovementView.fromJson(Map<String, dynamic> json) => MovementView(
    id: json['id'] as String,
    variantId: json['variantId'] as String,
    warehouseId: json['warehouseId'] as String,
    sequence: json['sequence'] as int,
    type: MovementType.fromApi(json['type'] as String),
    quantity: quantityFromJson(json['quantity']),
    onHandAfter: quantityFromJson(json['onHandAfter']),
    line: json['line'] as int?,
    unitCost: decimalOrNull(json['unitCost']),
    averageCostAfter: decimalOrNull(json['averageCostAfter']),
  );

  final String id;
  final String variantId;
  final String warehouseId;
  final int sequence;
  final MovementType type;

  /// Con signo.
  final Decimal quantity;
  final Decimal onHandAfter;
  final int? line;
  final Decimal? unitCost;
  final Decimal? averageCostAfter;
}

class BalanceView {
  const BalanceView({
    required this.variantId,
    required this.warehouseId,
    required this.onHand,
    this.averageCost,
  });

  factory BalanceView.fromJson(Map<String, dynamic> json) => BalanceView(
    variantId: json['variantId'] as String,
    warehouseId: json['warehouseId'] as String,
    onHand: quantityFromJson(json['onHand']),
    averageCost: decimalOrNull(json['averageCost']),
  );

  final String variantId;
  final String warehouseId;
  final Decimal onHand;
  final Decimal? averageCost;
}

/// `{ document, movements, balances }`; un balance por movimiento, en el
/// mismo orden.
class OperationResult<T> {
  const OperationResult({
    required this.document,
    required this.movements,
    required this.balances,
  });

  factory OperationResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> json) document,
  ) => OperationResult(
    document: document(json['document'] as Map<String, dynamic>),
    movements: [
      for (final m in json['movements'] as List<dynamic>)
        MovementView.fromJson(m as Map<String, dynamic>),
    ],
    balances: [
      for (final b in json['balances'] as List<dynamic>)
        BalanceView.fromJson(b as Map<String, dynamic>),
    ],
  );

  final T document;
  final List<MovementView> movements;
  final List<BalanceView> balances;
}
