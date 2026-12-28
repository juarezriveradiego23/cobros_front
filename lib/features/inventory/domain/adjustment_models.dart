/// Ajustes de inventario (`/api/v1/inventory/adjustments`). Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

/// Si el motivo pide, permite o prohíbe el costo unitario.
enum CostRule { required, optional, forbidden }

/// Motivo del ajuste y sus reglas (design §5.5).
enum AdjustmentReason {
  physicalCount('physical_count', 'Conteo físico'),
  shrinkage('shrinkage', 'Merma'),
  damage('damage', 'Daño'),
  expiry('expiry', 'Caducidad'),
  initialStock('initial_stock', 'Existencia inicial'),
  correction('correction', 'Corrección');

  const AdjustmentReason(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static AdjustmentReason fromApi(String value) =>
      values.firstWhere((r) => r.apiValue == value);

  /// Se captura la cantidad contada en lugar de la cantidad.
  bool get usesCountedQuantity => this == physicalCount;

  /// Se captura la cantidad (> 0).
  bool get usesQuantity => this != physicalCount;

  /// Se captura la dirección (solo la corrección).
  bool get usesDirection => this == correction;

  /// Regla del costo; en la corrección depende de [direction].
  CostRule costRule([StockDirection? direction]) => switch (this) {
    initialStock => CostRule.required,
    physicalCount => CostRule.optional,
    correction =>
      direction == StockDirection.outbound
          ? CostRule.forbidden
          : CostRule.optional,
    shrinkage || damage || expiry => CostRule.forbidden,
  };
}

enum AdjustmentStatus {
  draft('Borrador'),
  applied('Aplicado'),
  cancelled('Cancelado');

  const AdjustmentStatus(this.label);

  final String label;

  String get apiValue => name;

  static AdjustmentStatus fromApi(String value) => values.byName(value);
}

/// Partida de un ajuste.
class AdjustmentItem {
  const AdjustmentItem({
    required this.id,
    required this.line,
    required this.variant,
    required this.product,
    required this.unit,
    this.direction,
    this.quantity,
    this.countedQuantity,
    this.expectedQuantity,
    this.difference,
    this.currentOnHand,
    this.onHandAfter,
    this.unitCost,
    this.appliedUnitCost,
  });

  factory AdjustmentItem.fromJson(Map<String, dynamic> json) => AdjustmentItem(
    id: json['id'] as String,
    line: json['line'] as int,
    variant: VariantRef.fromJson(_map(json['variant'])),
    product: ProductRef.fromJson(_map(json['product'])),
    unit: StockUnit.fromJson(_map(json['unit'])),
    direction: StockDirection.fromApiOrNull(json['direction']),
    quantity: decimalOrNull(json['quantity']),
    countedQuantity: decimalOrNull(json['countedQuantity']),
    expectedQuantity: decimalOrNull(json['expectedQuantity']),
    difference: decimalOrNull(json['difference']),
    currentOnHand: decimalOrNull(json['currentOnHand']),
    onHandAfter: decimalOrNull(json['onHandAfter']),
    unitCost: decimalOrNull(json['unitCost']),
    appliedUnitCost: decimalOrNull(json['appliedUnitCost']),
  );

  final String id;
  final int line;
  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;
  final StockDirection? direction;
  final Decimal? quantity;
  final Decimal? countedQuantity;
  final Decimal? expectedQuantity;
  final Decimal? difference;

  /// Solo en borrador: existencia actual en el almacén.
  final Decimal? currentOnHand;
  final Decimal? onHandAfter;
  final Decimal? unitCost;
  final Decimal? appliedUnitCost;
}

class AdjustmentSummary {
  const AdjustmentSummary({
    required this.id,
    required this.folio,
    required this.warehouse,
    required this.reason,
    required this.status,
    required this.itemCount,
    this.createdBy,
    required this.createdAt,
    this.appliedAt,
  });

  factory AdjustmentSummary.fromJson(Map<String, dynamic> json) =>
      AdjustmentSummary(
        id: json['id'] as String,
        folio: json['folio'] as String,
        warehouse: WarehouseRef.fromJson(_map(json['warehouse'])),
        reason: AdjustmentReason.fromApi(json['reason'] as String),
        status: AdjustmentStatus.fromApi(json['status'] as String),
        itemCount: json['itemCount'] as int,
        createdBy: ActorRef.fromJsonOrNull(json['createdBy']),
        createdAt: DateTime.parse(json['createdAt'] as String),
        appliedAt: json['appliedAt'] == null
            ? null
            : DateTime.parse(json['appliedAt'] as String),
      );

  final String id;
  final String folio;
  final WarehouseRef warehouse;
  final AdjustmentReason reason;
  final AdjustmentStatus status;
  final int itemCount;
  final ActorRef? createdBy;
  final DateTime createdAt;
  final DateTime? appliedAt;
}

typedef AdjustmentPage = InventoryPage<AdjustmentSummary>;

class AdjustmentDetail extends AdjustmentSummary {
  const AdjustmentDetail({
    required super.id,
    required super.folio,
    required super.warehouse,
    required super.reason,
    required super.status,
    required super.itemCount,
    super.createdBy,
    required super.createdAt,
    super.appliedAt,
    this.notes,
    this.appliedBy,
    this.cancelledBy,
    this.cancelledAt,
    required this.updatedAt,
    required this.items,
  });

  factory AdjustmentDetail.fromJson(Map<String, dynamic> json) {
    final s = AdjustmentSummary.fromJson(json);
    return AdjustmentDetail(
      id: s.id,
      folio: s.folio,
      warehouse: s.warehouse,
      reason: s.reason,
      status: s.status,
      itemCount: s.itemCount,
      createdBy: s.createdBy,
      createdAt: s.createdAt,
      appliedAt: s.appliedAt,
      notes: json['notes'] as String?,
      appliedBy: ActorRef.fromJsonOrNull(json['appliedBy']),
      cancelledBy: ActorRef.fromJsonOrNull(json['cancelledBy']),
      cancelledAt: json['cancelledAt'] == null
          ? null
          : DateTime.parse(json['cancelledAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      items: [
        for (final i in json['items'] as List<dynamic>)
          AdjustmentItem.fromJson(_map(i)),
      ],
    );
  }

  final String? notes;
  final ActorRef? appliedBy;
  final ActorRef? cancelledBy;
  final DateTime? cancelledAt;
  final DateTime updatedAt;
  final List<AdjustmentItem> items;
}

/// Partida capturada en el formulario.
class AdjustmentDraftItem {
  const AdjustmentDraftItem({
    required this.variantId,
    required this.precision,
    this.quantity,
    this.direction,
    this.countedQuantity,
    this.unitCost,
  });

  final String variantId;

  /// Decimales de la unidad, para el JSON de las cantidades.
  final int precision;
  final Decimal? quantity;
  final StockDirection? direction;
  final Decimal? countedQuantity;
  final Decimal? unitCost;

  Map<String, dynamic> toJson() => {
    'variantId': variantId,
    if (quantity != null) 'quantity': quantityToJson(quantity!, precision),
    if (direction != null) 'direction': direction!.apiValue,
    if (countedQuantity != null)
      'countedQuantity': quantityToJson(countedQuantity!, precision),
    if (unitCost != null) 'unitCost': costToJson(unitCost!),
  };
}

/// Cuerpo de `POST` y `PUT /inventory/adjustments`.
class AdjustmentDraft {
  const AdjustmentDraft({
    required this.warehouseId,
    required this.reason,
    this.notes,
    required this.items,
  });

  final String warehouseId;
  final AdjustmentReason reason;
  final String? notes;
  final List<AdjustmentDraftItem> items;

  Map<String, dynamic> toJson() {
    final trimmed = notes?.trim();
    return {
      'warehouseId': warehouseId,
      'reason': reason.apiValue,
      if (trimmed != null && trimmed.isNotEmpty) 'notes': trimmed,
      'items': [for (final i in items) i.toJson()],
    };
  }
}
