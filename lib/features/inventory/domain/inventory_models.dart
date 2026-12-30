/// Modelos de existencias, almacenes y kardex (`/api/v1/inventory`,
/// `/api/v1/warehouses`). Dart puro: no importa Flutter ni `material_ui`.
/// Cantidades, costos e importes son [Decimal]; las claves de costo que la
/// API omite sin `inventory.read_costs` quedan en `null`.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

/// Inicio y fin de los días locales [start] y [end] como instantes UTC con
/// milisegundos (`2026-12-01T06:00:00.000Z`, `2026-12-04T05:59:59.999Z`), el
/// formato de `from` y `to` de la API.
({String from, String to}) dayRangeToQuery(DateTime start, DateTime end) => (
  from: DateTime(start.year, start.month, start.day).toUtc().toIso8601String(),
  to: DateTime(
    end.year,
    end.month,
    end.day,
    23,
    59,
    59,
    999,
  ).toUtc().toIso8601String(),
);

DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

/// Página de resultados (`{ items, total, page, pageSize }`).
class InventoryPage<T> {
  const InventoryPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  factory InventoryPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> item) item,
  ) => InventoryPage(
    items: [for (final e in json['items'] as List<dynamic>) item(_map(e))],
    total: json['total'] as int,
    page: json['page'] as int,
    pageSize: json['pageSize'] as int,
  );

  final List<T> items;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => page * pageSize < total;
}

/// Dirección de un movimiento o de una partida.
enum StockDirection {
  inbound('Entrada'),
  outbound('Salida');

  const StockDirection(this.label);

  final String label;

  String get apiValue => name;

  static StockDirection fromApi(String value) => values.byName(value);

  static StockDirection? fromApiOrNull(Object? value) =>
      value == null ? null : fromApi(value as String);
}

/// Tipo de movimiento del kardex.
enum MovementType {
  initialStock('initial_stock', 'Existencia inicial'),
  adjustmentIn('adjustment_in', 'Ajuste de entrada'),
  adjustmentOut('adjustment_out', 'Ajuste de salida'),
  transferOut('transfer_out', 'Salida por transferencia'),
  transferIn('transfer_in', 'Entrada por transferencia'),
  sale('sale', 'Venta'),
  saleCancellation('sale_cancellation', 'Cancelación de venta'),
  saleReturn('sale_return', 'Devolución de venta'),
  purchaseReceipt('purchase_receipt', 'Recepción de compra'),
  supplierReturn('supplier_return', 'Devolución a proveedor');

  const MovementType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static MovementType fromApi(String value) =>
      values.firstWhere((t) => t.apiValue == value);
}

class WarehouseRef {
  const WarehouseRef({
    required this.id,
    required this.code,
    required this.name,
    required this.isActive,
  });

  factory WarehouseRef.fromJson(Map<String, dynamic> json) => WarehouseRef(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    isActive: json['isActive'] as bool,
  );

  final String id;
  final String code;
  final String name;
  final bool isActive;

  /// `Principal (principal)`.
  String get label => '$name ($code)';
}

class WarehouseBranch {
  const WarehouseBranch({
    required this.id,
    required this.code,
    required this.name,
  });

  factory WarehouseBranch.fromJson(Map<String, dynamic> json) =>
      WarehouseBranch(
        id: json['id'] as String,
        code: json['code'] as String,
        name: json['name'] as String,
      );

  final String id;
  final String code;
  final String name;
}

/// `GET /warehouses` (por `code`).
class WarehouseInfo extends WarehouseRef {
  const WarehouseInfo({
    required super.id,
    required super.code,
    required super.name,
    required super.isActive,
    required this.branch,
    required this.isDefault,
    required this.createdAt,
    required this.updatedAt,
  });

  factory WarehouseInfo.fromJson(Map<String, dynamic> json) => WarehouseInfo(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    isActive: json['isActive'] as bool,
    branch: WarehouseBranch.fromJson(_map(json['branch'])),
    isDefault: json['isDefault'] as bool,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  final WarehouseBranch branch;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Unidad de la cantidad: símbolo y decimales.
class StockUnit {
  const StockUnit({required this.symbol, required this.precision});

  factory StockUnit.fromJson(Map<String, dynamic> json) => StockUnit(
    symbol: json['symbol'] as String,
    precision: json['precision'] as int,
  );

  final String symbol;
  final int precision;

  /// [formatQuantity] con la precisión y el símbolo de la unidad.
  String format(Decimal q) => formatQuantity(q, precision, symbol: symbol);
}

class VariantRef {
  const VariantRef({
    required this.id,
    required this.name,
    required this.sku,
    required this.isActive,
  });

  factory VariantRef.fromJson(Map<String, dynamic> json) => VariantRef(
    id: json['id'] as String,
    name: json['name'] as String,
    sku: json['sku'] as String,
    isActive: json['isActive'] as bool,
  );

  final String id;
  final String name;
  final String sku;
  final bool isActive;
}

class ProductRef {
  const ProductRef({
    required this.id,
    required this.name,
    required this.isActive,
  });

  factory ProductRef.fromJson(Map<String, dynamic> json) => ProductRef(
    id: json['id'] as String,
    name: json['name'] as String,
    isActive: json['isActive'] as bool,
  );

  final String id;
  final String name;
  final bool isActive;
}

class ActorRef {
  const ActorRef({required this.id, required this.username});

  factory ActorRef.fromJson(Map<String, dynamic> json) =>
      ActorRef(id: json['id'] as String, username: json['username'] as String);

  static ActorRef? fromJsonOrNull(Object? json) =>
      json == null ? null : ActorRef.fromJson(_map(json));

  final String id;
  final String username;
}

/// Saldo de una variante en un almacén.
class StockEntry {
  const StockEntry({
    required this.warehouse,
    required this.onHand,
    required this.reserved,
    required this.available,
    this.minimum,
    required this.belowMinimum,
    this.updatedAt,
    this.averageCost,
    this.stockValue,
    this._isNegative,
    this.costPendingQuantity,
  });

  factory StockEntry.fromJson(Map<String, dynamic> json) => StockEntry(
    warehouse: WarehouseRef.fromJson(_map(json['warehouse'])),
    isNegative: json['isNegative'] as bool?,
    onHand: quantityFromJson(json['onHand']),
    reserved: quantityFromJson(json['reserved']),
    available: quantityFromJson(json['available']),
    minimum: decimalOrNull(json['minimum']),
    belowMinimum: json['belowMinimum'] as bool,
    updatedAt: _dateOrNull(json['updatedAt']),
    averageCost: decimalOrNull(json['averageCost']),
    stockValue: decimalOrNull(json['stockValue']),
    costPendingQuantity: decimalOrNull(json['costPendingQuantity']),
  );

  final WarehouseRef warehouse;
  final Decimal onHand;
  final Decimal reserved;

  /// Existencia − reservado (puede ser negativo).
  final Decimal available;
  final Decimal? minimum;
  final bool belowMinimum;

  /// `null` si no hay fila de saldo.
  final DateTime? updatedAt;

  /// Solo con `inventory.read_costs`.
  final Decimal? averageCost;

  /// Solo con `inventory.read_costs`.
  final Decimal? stockValue;

  final bool? _isNegative;

  /// Vendido sin costo que ninguna entrada ha costeado. Solo en el listado de
  /// existencias y en el saldo del kardex (`null` en los demás).
  final Decimal? costPendingQuantity;

  /// Hay ventas pendientes de costo.
  bool get hasCostPending =>
      costPendingQuantity != null && costPendingQuantity! > Decimal.zero;

  /// Existencia menor que 0 (ventas con `allow_negative_stock`): `isNegative`
  /// de la API o, si no viene, `onHand < 0`.
  bool get isNegative => _isNegative ?? onHand < Decimal.zero;
}

/// Fila de `GET /inventory/stock`.
class StockRow extends StockEntry {
  const StockRow({
    required super.warehouse,
    required super.onHand,
    required super.reserved,
    required super.available,
    super.minimum,
    required super.belowMinimum,
    super.updatedAt,
    super.averageCost,
    super.stockValue,
    super.isNegative,
    super.costPendingQuantity,
    required this.inventoryId,
    required this.variant,
    required this.product,
    required this.unit,
  });

  factory StockRow.fromJson(Map<String, dynamic> json) {
    final e = StockEntry.fromJson(json);
    return StockRow(
      warehouse: e.warehouse,
      onHand: e.onHand,
      reserved: e.reserved,
      available: e.available,
      minimum: e.minimum,
      belowMinimum: e.belowMinimum,
      updatedAt: e.updatedAt,
      averageCost: e.averageCost,
      stockValue: e.stockValue,
      isNegative: e.isNegative,
      costPendingQuantity: e.costPendingQuantity,
      inventoryId: json['inventoryId'] as String,
      variant: VariantRef.fromJson(_map(json['variant'])),
      product: ProductRef.fromJson(_map(json['product'])),
      unit: StockUnit.fromJson(_map(json['unit'])),
    );
  }

  final String inventoryId;
  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;
}

typedef StockPage = InventoryPage<StockRow>;

/// `GET /inventory/variants/:id/stock`: un saldo por almacén activo.
class VariantStock {
  const VariantStock({
    required this.variant,
    required this.product,
    required this.unit,
    required this.warehouses,
  });

  factory VariantStock.fromJson(Map<String, dynamic> json) => VariantStock(
    variant: VariantRef.fromJson(_map(json['variant'])),
    product: ProductRef.fromJson(_map(json['product'])),
    unit: StockUnit.fromJson(_map(json['unit'])),
    warehouses: [
      for (final w in json['warehouses'] as List<dynamic>)
        StockEntry.fromJson(_map(w)),
    ],
  );

  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;
  final List<StockEntry> warehouses;
}

class ProductVariantStock {
  const ProductVariantStock({required this.variant, required this.warehouses});

  factory ProductVariantStock.fromJson(Map<String, dynamic> json) =>
      ProductVariantStock(
        variant: VariantRef.fromJson(_map(json['variant'])),
        warehouses: [
          for (final w in json['warehouses'] as List<dynamic>)
            StockEntry.fromJson(_map(w)),
        ],
      );

  final VariantRef variant;
  final List<StockEntry> warehouses;
}

/// `GET /inventory/products/:id/stock`.
class ProductStock {
  const ProductStock({
    required this.product,
    required this.unit,
    required this.variants,
  });

  factory ProductStock.fromJson(Map<String, dynamic> json) => ProductStock(
    product: ProductRef.fromJson(_map(json['product'])),
    unit: StockUnit.fromJson(_map(json['unit'])),
    variants: [
      for (final v in json['variants'] as List<dynamic>)
        ProductVariantStock.fromJson(_map(v)),
    ],
  );

  final ProductRef product;
  final StockUnit unit;
  final List<ProductVariantStock> variants;
}

/// Resultado del buscador de variantes de un almacén.
class VariantOption {
  const VariantOption({
    required this.variant,
    required this.product,
    required this.unit,
    this.primaryBarcode,
    required this.onHand,
    required this.reserved,
    required this.available,
    this.averageCost,
    this.taxProfile,
  });

  factory VariantOption.fromJson(Map<String, dynamic> json) => VariantOption(
    variant: VariantRef.fromJson(_map(json['variant'])),
    product: ProductRef.fromJson(_map(json['product'])),
    unit: StockUnit.fromJson(_map(json['unit'])),
    primaryBarcode: json['primaryBarcode'] as String?,
    onHand: quantityFromJson(json['onHand']),
    reserved: quantityFromJson(json['reserved']),
    available: quantityFromJson(json['available']),
    averageCost: decimalOrNull(json['averageCost']),
    taxProfile: switch (json['taxProfile']) {
      final String value => TaxProfile.fromApi(value),
      _ => null,
    },
  );

  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;
  final String? primaryBarcode;
  final Decimal onHand;
  final Decimal reserved;
  final Decimal available;
  final Decimal? averageCost;

  /// Perfil de IVA del producto (tasa por defecto de una partida de compra);
  /// `null` si la API no lo manda.
  final TaxProfile? taxProfile;
}

typedef VariantOptionPage = InventoryPage<VariantOption>;

/// Documento que originó un movimiento.
class DocumentRef {
  const DocumentRef({
    required this.type,
    required this.id,
    required this.folio,
    this.purchaseOrderId,
    this.purchaseOrderFolio,
  });

  factory DocumentRef.fromJson(Map<String, dynamic> json) {
    final order = json['purchaseOrder'] as Map<String, dynamic>?;
    return DocumentRef(
      type: json['type'] as String,
      id: json['id'] as String,
      folio: json['folio'] as String,
      purchaseOrderId: order?['id'] as String?,
      purchaseOrderFolio: order?['folio'] as String?,
    );
  }

  /// `adjustment`, `transfer`, `sale` (también en `sale_cancellation`) o
  /// `purchase_receipt` (la recepción; [id] y [folio] son los de la
  /// recepción y la orden va en [purchaseOrderId] y [purchaseOrderFolio]).
  final String type;
  final String id;
  final String folio;
  final String? purchaseOrderId;
  final String? purchaseOrderFolio;

  bool get isPurchaseReceipt => type == 'purchase_receipt';

  /// `RC-MATRIZ-000001 (OC-MATRIZ-000001)` en una recepción; si no, el folio.
  String get label {
    final order = purchaseOrderFolio;
    return isPurchaseReceipt && order != null ? '$folio ($order)' : folio;
  }

  /// Ruta de la app del documento (la recepción abre su orden de compra).
  String get path => switch (type) {
    'transfer' => '/inventory/transfers/$id',
    'sale' => '/sales/$id',
    'purchase_receipt' => '/purchases/$purchaseOrderId',
    _ => '/inventory/adjustments/$id',
  };
}

/// El movimiento del otro lado de un tramo de costo resuelto: la entrada que
/// costeó una venta o la venta que costeó una entrada.
class CostLink {
  const CostLink({
    required this.movementId,
    required this.sequence,
    required this.type,
    this.document,
    required this.quantity,
    required this.unitCost,
    required this.amount,
  });

  factory CostLink.fromJson(Map<String, dynamic> json) {
    final document = json['document'];
    return CostLink(
      movementId: json['movementId'] as String,
      sequence: json['sequence'] as int,
      type: MovementType.fromApi(json['type'] as String),
      document: document == null ? null : DocumentRef.fromJson(_map(document)),
      quantity: quantityFromJson(json['quantity']),
      unitCost: Decimal.parse(json['unitCost'] as String),
      amount: Decimal.parse(json['amount'] as String),
    );
  }

  final String movementId;
  final int sequence;
  final MovementType type;
  final DocumentRef? document;
  final Decimal quantity;
  final Decimal unitCost;
  final Decimal amount;
}

/// Estado del costo de una venta que salió sin costo.
enum CostResolutionStatus {
  pending('pending'),
  partial('partial'),
  resolved('resolved'),
  cancelled('cancelled');

  const CostResolutionStatus(this.apiValue);

  final String apiValue;

  static CostResolutionStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value);
}

/// Costo de una salida de venta sin costo (solo con `inventory.read_costs`).
class CostResolution {
  const CostResolution({
    required this.status,
    required this.resolvedQuantity,
    required this.pendingQuantity,
    this.unitCost,
    required this.sources,
  });

  factory CostResolution.fromJson(Map<String, dynamic> json) => CostResolution(
    status: CostResolutionStatus.fromApi(json['status'] as String),
    resolvedQuantity: quantityFromJson(json['resolvedQuantity']),
    pendingQuantity: quantityFromJson(json['pendingQuantity']),
    unitCost: decimalOrNull(json['unitCost']),
    sources: [
      for (final e in json['sources'] as List<dynamic>)
        CostLink.fromJson(_map(e)),
    ],
  );

  final CostResolutionStatus status;
  final Decimal resolvedQuantity;
  final Decimal pendingQuantity;

  /// Solo con [CostResolutionStatus.resolved].
  final Decimal? unitCost;

  /// Entradas que la costearon, por `sequence`.
  final List<CostLink> sources;
}

class KardexEntry {
  const KardexEntry({
    required this.id,
    required this.sequence,
    required this.createdAt,
    required this.type,
    required this.direction,
    required this.quantity,
    required this.onHandAfter,
    this.document,
    this.actor,
    this.unitCost,
    this.averageCostAfter,
    this.costPendingQuantity,
    this.costResolution,
    this.resolves = const [],
  });

  factory KardexEntry.fromJson(Map<String, dynamic> json) {
    final document = json['document'];
    final resolution = json['costResolution'];
    return KardexEntry(
      id: json['id'] as String,
      sequence: json['sequence'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
      type: MovementType.fromApi(json['type'] as String),
      direction: StockDirection.fromApi(json['direction'] as String),
      quantity: quantityFromJson(json['quantity']),
      onHandAfter: quantityFromJson(json['onHandAfter']),
      document: document == null ? null : DocumentRef.fromJson(_map(document)),
      actor: ActorRef.fromJsonOrNull(json['actor']),
      unitCost: decimalOrNull(json['unitCost']),
      averageCostAfter: decimalOrNull(json['averageCostAfter']),
      costPendingQuantity: decimalOrNull(json['costPendingQuantity']),
      costResolution: resolution == null
          ? null
          : CostResolution.fromJson(_map(resolution)),
      resolves: [
        for (final e in json['resolves'] as List<dynamic>? ?? const [])
          CostLink.fromJson(_map(e)),
      ],
    );
  }

  final String id;
  final int sequence;
  final DateTime createdAt;
  final MovementType type;
  final StockDirection direction;

  /// Con signo: `-2` en las salidas.
  final Decimal quantity;
  final Decimal onHandAfter;
  final DocumentRef? document;
  final ActorRef? actor;
  final Decimal? unitCost;
  final Decimal? averageCostAfter;

  /// Venta que salió sin costo: lo que falta costear (`0` si ya no o si se
  /// canceló); `null` en los demás renglones.
  final Decimal? costPendingQuantity;

  /// Solo con `inventory.read_costs`, en la venta que salió sin costo.
  final CostResolution? costResolution;

  /// Solo con `inventory.read_costs`, en las entradas: las ventas que costeó.
  final List<CostLink> resolves;
}

/// `GET /inventory/variants/:v/warehouses/:w/kardex`.
class KardexPage extends InventoryPage<KardexEntry> {
  const KardexPage({
    required this.variant,
    required this.product,
    required this.unit,
    required this.balance,
    required super.items,
    required super.total,
    required super.page,
    required super.pageSize,
  });

  factory KardexPage.fromJson(Map<String, dynamic> json) {
    final page = InventoryPage.fromJson(json, KardexEntry.fromJson);
    return KardexPage(
      variant: VariantRef.fromJson(_map(json['variant'])),
      product: ProductRef.fromJson(_map(json['product'])),
      unit: StockUnit.fromJson(_map(json['unit'])),
      balance: StockEntry.fromJson(_map(json['balance'])),
      items: page.items,
      total: page.total,
      page: page.page,
      pageSize: page.pageSize,
    );
  }

  final VariantRef variant;
  final ProductRef product;
  final StockUnit unit;

  /// Saldo actual, aunque el filtro no traiga renglones.
  final StockEntry balance;
}
