/// Transferencias entre almacenes (`/api/v1/inventory/transfers`). Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

enum TransferStatus {
  draft('Borrador'),
  sent('Enviada'),
  received('Recibida'),
  cancelled('Cancelada');

  const TransferStatus(this.label);

  final String label;

  String get apiValue => name;

  static TransferStatus fromApi(String value) => values.byName(value);
}

/// Partida de una transferencia.
class TransferItem {
  const TransferItem({
    required this.id,
    required this.line,
    required this.variant,
    required this.product,
    required this.unit,
    required this.quantity,
    this.receivedQuantity,
    this.shortageQuantity,
    this.sentUnitCost,
    this.shortageValue,
  });

  factory TransferItem.fromJson(Map<String, dynamic> json) => TransferItem(
    id: json['id'] as String,
    line: json['line'] as int,
    variant: VariantRef.fromJson(_map(json['variant'])),
    product: ProductRef.fromJson(_map(json['product'])),
    unit: StockUnit.fromJson(_map(json['unit'])),
    quantity: quantityFromJson(json['quantity']),
    receivedQuantity: decimalOrNull(json['receivedQuantity']),
    shortageQuantity: decimalOrNull(json['shortageQuantity']),
    sentUnitCost: decimalOrNull(json['sentUnitCost']),
    shortageValue: decimalOrNull(json['shortageValue']),
  );

  final String id;
  final int line;
  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;

  /// Enviada.
  final Decimal quantity;
  final Decimal? receivedQuantity;
  final Decimal? shortageQuantity;
  final Decimal? sentUnitCost;
  final Decimal? shortageValue;
}

class TransferSummary {
  const TransferSummary({
    required this.id,
    required this.folio,
    required this.source,
    required this.destination,
    required this.status,
    required this.itemCount,
    this.createdBy,
    required this.createdAt,
    this.sentAt,
    this.receivedAt,
  });

  factory TransferSummary.fromJson(Map<String, dynamic> json) =>
      TransferSummary(
        id: json['id'] as String,
        folio: json['folio'] as String,
        source: WarehouseRef.fromJson(_map(json['source'])),
        destination: WarehouseRef.fromJson(_map(json['destination'])),
        status: TransferStatus.fromApi(json['status'] as String),
        itemCount: json['itemCount'] as int,
        createdBy: ActorRef.fromJsonOrNull(json['createdBy']),
        createdAt: DateTime.parse(json['createdAt'] as String),
        sentAt: _dateOrNull(json['sentAt']),
        receivedAt: _dateOrNull(json['receivedAt']),
      );

  final String id;
  final String folio;
  final WarehouseRef source;
  final WarehouseRef destination;
  final TransferStatus status;
  final int itemCount;
  final ActorRef? createdBy;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? receivedAt;
}

typedef TransferPage = InventoryPage<TransferSummary>;

class TransferDetail extends TransferSummary {
  const TransferDetail({
    required super.id,
    required super.folio,
    required super.source,
    required super.destination,
    required super.status,
    required super.itemCount,
    super.createdBy,
    required super.createdAt,
    super.sentAt,
    super.receivedAt,
    this.notes,
    this.sentBy,
    this.receivedBy,
    this.cancelledBy,
    this.cancelledAt,
    required this.updatedAt,
    required this.items,
    this.shortageValueTotal,
  });

  factory TransferDetail.fromJson(Map<String, dynamic> json) {
    final s = TransferSummary.fromJson(json);
    return TransferDetail(
      id: s.id,
      folio: s.folio,
      source: s.source,
      destination: s.destination,
      status: s.status,
      itemCount: s.itemCount,
      createdBy: s.createdBy,
      createdAt: s.createdAt,
      sentAt: s.sentAt,
      receivedAt: s.receivedAt,
      notes: json['notes'] as String?,
      sentBy: ActorRef.fromJsonOrNull(json['sentBy']),
      receivedBy: ActorRef.fromJsonOrNull(json['receivedBy']),
      cancelledBy: ActorRef.fromJsonOrNull(json['cancelledBy']),
      cancelledAt: _dateOrNull(json['cancelledAt']),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      items: [
        for (final i in json['items'] as List<dynamic>)
          TransferItem.fromJson(_map(i)),
      ],
      shortageValueTotal: decimalOrNull(json['shortageValueTotal']),
    );
  }

  final String? notes;
  final ActorRef? sentBy;
  final ActorRef? receivedBy;
  final ActorRef? cancelledBy;
  final DateTime? cancelledAt;
  final DateTime updatedAt;
  final List<TransferItem> items;

  /// Solo con `inventory.read_costs`; `null` antes de recibir.
  final Decimal? shortageValueTotal;
}

/// Partida capturada en el formulario.
class TransferDraftItem {
  const TransferDraftItem({
    required this.variantId,
    required this.quantity,
    required this.precision,
  });

  final String variantId;
  final Decimal quantity;
  final int precision;

  Map<String, dynamic> toJson() => {
    'variantId': variantId,
    'quantity': quantityToJson(quantity, precision),
  };
}

/// Cuerpo de `POST` y `PUT /inventory/transfers`.
class TransferDraft {
  const TransferDraft({
    required this.sourceWarehouseId,
    required this.destinationWarehouseId,
    this.notes,
    required this.items,
  });

  final String sourceWarehouseId;
  final String destinationWarehouseId;
  final String? notes;
  final List<TransferDraftItem> items;

  Map<String, dynamic> toJson() {
    final trimmed = notes?.trim();
    return {
      'sourceWarehouseId': sourceWarehouseId,
      'destinationWarehouseId': destinationWarehouseId,
      if (trimmed != null && trimmed.isNotEmpty) 'notes': trimmed,
      'items': [for (final i in items) i.toJson()],
    };
  }
}

/// Cantidad recibida de una partida (`POST …/receive`).
class ReceiveLine {
  const ReceiveLine({
    required this.itemId,
    required this.receivedQuantity,
    required this.precision,
  });

  final String itemId;
  final Decimal receivedQuantity;
  final int precision;

  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'receivedQuantity': quantityToJson(receivedQuantity, precision),
  };
}
