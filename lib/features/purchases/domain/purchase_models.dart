/// Modelos de órdenes de compra y recepciones (`/api/v1/purchase-orders`,
/// design de compras §5.2 y §15.2). Dart puro. Cantidades, costos e importes
/// son [Decimal]; las claves de costo que la API omite sin
/// `inventory.read_costs` quedan en `null`. Las fechas de día (`YYYY-MM-DD`)
/// quedan como texto.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/operation_result.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart'
    show singleVariantName;
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';

export 'package:cobros_front/features/pos/domain/cart.dart'
    show DiscountInput, DiscountType;

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

Decimal? _moneyOrNull(Object? value) =>
    value == null ? null : moneyFromJson(value);

String? _trimToNull(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// Estado de la orden (design de compras §3).
enum PurchaseOrderStatus {
  draft('draft', 'Borrador'),
  authorized('authorized', 'Autorizada'),
  partiallyReceived('partially_received', 'Parcialmente recibida'),
  received('received', 'Recibida'),
  closed('closed', 'Cerrada'),
  cancelled('cancelled', 'Cancelada');

  const PurchaseOrderStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  /// Puede recibir mercancía.
  bool get isReceivable => this == authorized || this == partiallyReceived;

  static PurchaseOrderStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value);

  static PurchaseOrderStatus? fromApiOrNull(Object? value) =>
      value == null ? null : fromApi(value as String);
}

enum PurchaseOrderOrigin {
  normal('normal', 'Orden de compra'),
  direct('direct', 'Recepción directa');

  const PurchaseOrderOrigin(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PurchaseOrderOrigin fromApi(String value) =>
      values.firstWhere((o) => o.apiValue == value);
}

enum PaymentTerms {
  cash('cash', 'Contado'),
  credit('credit', 'Crédito');

  const PaymentTerms(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentTerms fromApi(String value) =>
      values.firstWhere((t) => t.apiValue == value);
}

/// Estado de pago de una recepción (hoy siempre `pending`, D13).
enum PurchasePaymentStatus {
  pending('pending', 'Pendiente de pago'),
  partiallyPaid('partially_paid', 'Pagada en parte'),
  paid('paid', 'Pagada');

  const PurchasePaymentStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PurchasePaymentStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value);
}

/// Vencimiento del filtro de la lista.
enum DueStatus {
  dueSoon('due_soon', 'Por vencer'),
  overdue('overdue', 'Vencidas');

  const DueStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

class BranchRef {
  const BranchRef({required this.id, required this.code, required this.name});

  factory BranchRef.fromJson(Map<String, dynamic> json) => BranchRef(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
  );

  final String id;
  final String code;
  final String name;
}

/// Proveedor de la fila del listado.
class PurchaseSupplierRef {
  const PurchaseSupplierRef({
    required this.id,
    required this.legalName,
    this.tradeName,
  });

  factory PurchaseSupplierRef.fromJson(Map<String, dynamic> json) =>
      PurchaseSupplierRef(
        id: json['id'] as String,
        legalName: json['legalName'] as String,
        tradeName: json['tradeName'] as String?,
      );

  final String id;
  final String legalName;
  final String? tradeName;

  String get displayName => tradeName ?? legalName;
}

/// Datos vigentes del proveedor en el detalle (D12).
class PurchaseSupplier extends PurchaseSupplierRef {
  const PurchaseSupplier({
    required super.id,
    required super.legalName,
    super.tradeName,
    this.rfc,
    this.phone,
    this.email,
    required this.creditDays,
    required this.isActive,
    required this.contacts,
  });

  factory PurchaseSupplier.fromJson(Map<String, dynamic> json) =>
      PurchaseSupplier(
        id: json['id'] as String,
        legalName: json['legalName'] as String,
        tradeName: json['tradeName'] as String?,
        rfc: json['rfc'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        creditDays: json['creditDays'] as int,
        isActive: json['isActive'] as bool,
        contacts: [
          for (final c in json['contacts'] as List<dynamic>)
            SupplierContact.fromJson(_map(c)),
        ],
      );

  final String? rfc;
  final String? phone;
  final String? email;
  final int creditDays;
  final bool isActive;

  /// En el orden de captura (`position`, R4).
  final List<SupplierContact> contacts;
}

/// Desglose por tasa: base (Σ N) e IVA (Σ IVA) del perfil.
class PurchaseTaxDetail {
  const PurchaseTaxDetail({
    required this.taxProfile,
    required this.taxRate,
    required this.base,
    required this.tax,
  });

  factory PurchaseTaxDetail.fromJson(Map<String, dynamic> json) =>
      PurchaseTaxDetail(
        taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
        taxRate: Decimal.parse(json['taxRate'] as String),
        base: moneyFromJson(json['base']),
        tax: moneyFromJson(json['tax']),
      );

  final TaxProfile taxProfile;

  /// Fracción (`0.16`).
  final Decimal taxRate;
  final Decimal base;
  final Decimal tax;
}

/// Totales de la orden o de una recepción (solo con `inventory.read_costs`).
class PurchaseTotals {
  const PurchaseTotals({
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.taxDetails,
  });

  factory PurchaseTotals.fromJson(Map<String, dynamic> json) => PurchaseTotals(
    subtotal: moneyFromJson(json['subtotal']),
    discountTotal: moneyFromJson(json['discountTotal']),
    taxTotal: moneyFromJson(json['taxTotal']),
    total: moneyFromJson(json['total']),
    taxDetails: [
      for (final d in json['taxDetails'] as List<dynamic>)
        PurchaseTaxDetail.fromJson(_map(d)),
    ],
  );

  static PurchaseTotals? fromJsonOrNull(Object? json) =>
      json == null ? null : PurchaseTotals.fromJson(_map(json));

  final Decimal subtotal;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;

  /// En el orden de los perfiles, solo los presentes.
  final List<PurchaseTaxDetail> taxDetails;
}

/// Unidad de la partida (fotografía de la orden).
class PurchaseUnit extends StockUnit {
  const PurchaseUnit({
    required this.code,
    required super.symbol,
    required super.precision,
  });

  factory PurchaseUnit.fromJson(Map<String, dynamic> json) => PurchaseUnit(
    code: json['code'] as String,
    symbol: json['symbol'] as String,
    precision: json['precision'] as int,
  );

  final String code;
}

/// Fila de `GET /purchase-orders`.
class PurchaseOrderSummary {
  const PurchaseOrderSummary({
    required this.id,
    required this.folio,
    required this.status,
    required this.origin,
    required this.createdAt,
    this.authorizedAt,
    this.receivedAt,
    required this.itemCount,
    required this.supplier,
    required this.warehouse,
    required this.branch,
    this.earliestDueDate,
    this.total,
  });

  factory PurchaseOrderSummary.fromJson(Map<String, dynamic> json) =>
      PurchaseOrderSummary(
        id: json['id'] as String,
        folio: json['folio'] as String,
        status: PurchaseOrderStatus.fromApi(json['status'] as String),
        origin: PurchaseOrderOrigin.fromApi(json['origin'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        authorizedAt: _dateOrNull(json['authorizedAt']),
        receivedAt: _dateOrNull(json['receivedAt']),
        itemCount: json['itemCount'] as int,
        supplier: PurchaseSupplierRef.fromJson(_map(json['supplier'])),
        warehouse: WarehouseRef.fromJson(_map(json['warehouse'])),
        branch: BranchRef.fromJson(_map(json['branch'])),
        earliestDueDate: json['earliestDueDate'] as String?,
        total: _moneyOrNull(json['total']),
      );

  final String id;
  final String folio;
  final PurchaseOrderStatus status;
  final PurchaseOrderOrigin origin;
  final DateTime createdAt;
  final DateTime? authorizedAt;
  final DateTime? receivedAt;
  final int itemCount;
  final PurchaseSupplierRef supplier;
  final WarehouseRef warehouse;
  final BranchRef branch;

  /// Mínimo vencimiento (`YYYY-MM-DD`) de sus recepciones a crédito.
  final String? earliestDueDate;

  /// Solo con `inventory.read_costs`.
  final Decimal? total;
}

typedef PurchaseOrderPage = InventoryPage<PurchaseOrderSummary>;

/// Partida de la orden.
class PurchaseItemView {
  const PurchaseItemView({
    required this.id,
    required this.line,
    required this.variantId,
    required this.productId,
    required this.sku,
    required this.productName,
    required this.variantName,
    required this.unit,
    required this.isActive,
    required this.quantity,
    required this.receivedQuantity,
    required this.pendingQuantity,
    this.notReceivedQuantity,
    required this.taxProfile,
    required this.taxRate,
    this.unitCost,
    this.discount,
    this.grossAmount,
    this.discountAmount,
    this.netAmount,
    this.taxAmount,
    this.totalAmount,
    this.inventoryUnitCost,
  });

  factory PurchaseItemView.fromJson(Map<String, dynamic> json) =>
      PurchaseItemView(
        id: json['id'] as String,
        line: json['line'] as int,
        variantId: json['variantId'] as String,
        productId: json['productId'] as String,
        sku: json['sku'] as String,
        productName: json['productName'] as String,
        variantName: json['variantName'] as String,
        unit: PurchaseUnit.fromJson(_map(json['unit'])),
        isActive: json['isActive'] as bool,
        quantity: quantityFromJson(json['quantity']),
        receivedQuantity: quantityFromJson(json['receivedQuantity']),
        pendingQuantity: quantityFromJson(json['pendingQuantity']),
        notReceivedQuantity: decimalOrNull(json['notReceivedQuantity']),
        taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
        taxRate: Decimal.parse(json['taxRate'] as String),
        unitCost: decimalOrNull(json['unitCost']),
        discount: DiscountInput.fromJsonOrNull(json['discount']),
        grossAmount: _moneyOrNull(json['grossAmount']),
        discountAmount: _moneyOrNull(json['discountAmount']),
        netAmount: _moneyOrNull(json['netAmount']),
        taxAmount: _moneyOrNull(json['taxAmount']),
        totalAmount: _moneyOrNull(json['totalAmount']),
        inventoryUnitCost: decimalOrNull(json['inventoryUnitCost']),
      );

  final String id;
  final int line;
  final String variantId;
  final String productId;
  final String sku;
  final String productName;
  final String variantName;
  final PurchaseUnit unit;

  /// Variante y producto activos hoy (RN-23).
  final bool isActive;
  final Decimal quantity;
  final Decimal receivedQuantity;

  /// Pedida − recibida − no recibida (0 en una orden cerrada).
  final Decimal pendingQuantity;

  /// Solo en una orden cerrada con faltante.
  final Decimal? notReceivedQuantity;
  final TaxProfile taxProfile;
  final Decimal taxRate;

  // Solo con `inventory.read_costs`:
  final Decimal? unitCost;
  final DiscountInput? discount;
  final Decimal? grossAmount;
  final Decimal? discountAmount;
  final Decimal? netAmount;
  final Decimal? taxAmount;
  final Decimal? totalAmount;
  final Decimal? inventoryUnitCost;

  /// `Pinza de electricista` o `Playera Roja`: sin el nombre de la variante
  /// única.
  String get description =>
      variantName == singleVariantName || variantName.isEmpty
      ? productName
      : '$productName $variantName';
}

/// Renglón del historial de estados.
class PurchaseHistoryEntry {
  const PurchaseHistoryEntry({
    this.fromStatus,
    required this.status,
    required this.at,
    required this.actor,
    this.reason,
    this.receipt,
  });

  factory PurchaseHistoryEntry.fromJson(Map<String, dynamic> json) {
    final receipt = json['receipt'] as Map<String, dynamic>?;
    return PurchaseHistoryEntry(
      fromStatus: PurchaseOrderStatus.fromApiOrNull(json['fromStatus']),
      status: PurchaseOrderStatus.fromApi(json['status'] as String),
      at: DateTime.parse(json['at'] as String),
      actor: ActorRef.fromJson(_map(json['actor'])),
      reason: json['reason'] as String?,
      receipt: receipt == null
          ? null
          : (id: receipt['id'] as String, folio: receipt['folio'] as String),
    );
  }

  final PurchaseOrderStatus? fromStatus;
  final PurchaseOrderStatus status;
  final DateTime at;
  final ActorRef actor;
  final String? reason;
  final ({String id, String folio})? receipt;
}

/// Partida de una recepción.
class GoodsReceiptItemView {
  const GoodsReceiptItemView({
    required this.itemId,
    required this.line,
    required this.quantity,
    this.unitCost,
    this.grossAmount,
    this.discountAmount,
    this.netAmount,
    this.taxAmount,
    this.totalAmount,
  });

  factory GoodsReceiptItemView.fromJson(Map<String, dynamic> json) =>
      GoodsReceiptItemView(
        itemId: json['itemId'] as String,
        line: json['line'] as int,
        quantity: quantityFromJson(json['quantity']),
        unitCost: decimalOrNull(json['unitCost']),
        grossAmount: _moneyOrNull(json['grossAmount']),
        discountAmount: _moneyOrNull(json['discountAmount']),
        netAmount: _moneyOrNull(json['netAmount']),
        taxAmount: _moneyOrNull(json['taxAmount']),
        totalAmount: _moneyOrNull(json['totalAmount']),
      );

  final String itemId;
  final int line;
  final Decimal quantity;

  // Solo con `inventory.read_costs`:
  final Decimal? unitCost;
  final Decimal? grossAmount;
  final Decimal? discountAmount;
  final Decimal? netAmount;
  final Decimal? taxAmount;
  final Decimal? totalAmount;
}

/// Recepción de la orden.
class GoodsReceiptView {
  const GoodsReceiptView({
    required this.id,
    required this.folio,
    required this.receivedOn,
    required this.createdAt,
    required this.createdBy,
    this.invoiceFolio,
    this.invoiceDate,
    required this.paymentTerms,
    this.creditDays,
    this.dueDate,
    required this.paymentStatus,
    required this.items,
    this.totals,
  });

  factory GoodsReceiptView.fromJson(Map<String, dynamic> json) =>
      GoodsReceiptView(
        id: json['id'] as String,
        folio: json['folio'] as String,
        receivedOn: json['receivedOn'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        createdBy: ActorRef.fromJson(_map(json['createdBy'])),
        invoiceFolio: json['invoiceFolio'] as String?,
        invoiceDate: json['invoiceDate'] as String?,
        paymentTerms: PaymentTerms.fromApi(json['paymentTerms'] as String),
        creditDays: json['creditDays'] as int?,
        dueDate: json['dueDate'] as String?,
        paymentStatus: PurchasePaymentStatus.fromApi(
          json['paymentStatus'] as String,
        ),
        items: [
          for (final i in json['items'] as List<dynamic>)
            GoodsReceiptItemView.fromJson(_map(i)),
        ],
        totals: PurchaseTotals.fromJsonOrNull(json['totals']),
      );

  final String id;
  final String folio;

  /// `YYYY-MM-DD`.
  final String receivedOn;
  final DateTime createdAt;
  final ActorRef createdBy;
  final String? invoiceFolio;

  /// `YYYY-MM-DD`.
  final String? invoiceDate;
  final PaymentTerms paymentTerms;
  final int? creditDays;

  /// `YYYY-MM-DD`; solo a crédito.
  final String? dueDate;
  final PurchasePaymentStatus paymentStatus;
  final List<GoodsReceiptItemView> items;

  /// Solo con `inventory.read_costs`.
  final PurchaseTotals? totals;
}

/// `GET /purchase-orders/:id` y la respuesta de los comandos.
class PurchaseOrderDetail extends PurchaseOrderSummary {
  const PurchaseOrderDetail({
    required super.id,
    required super.folio,
    required super.status,
    required super.origin,
    required super.createdAt,
    super.authorizedAt,
    super.receivedAt,
    required super.itemCount,
    required PurchaseSupplier super.supplier,
    required super.warehouse,
    required super.branch,
    super.earliestDueDate,
    super.total,
    required this.version,
    this.notes,
    this.expectedDate,
    required this.updatedAt,
    required this.createdBy,
    this.authorizedBy,
    this.closedBy,
    this.cancelledBy,
    this.closedAt,
    this.closeReason,
    this.cancelledAt,
    this.cancelReason,
    required this.header,
    required this.items,
    this.totals,
    required this.history,
    required this.receipts,
  });

  factory PurchaseOrderDetail.fromJson(Map<String, dynamic> json) {
    final s = PurchaseOrderSummary.fromJson(json);
    return PurchaseOrderDetail(
      id: s.id,
      folio: s.folio,
      status: s.status,
      origin: s.origin,
      createdAt: s.createdAt,
      authorizedAt: s.authorizedAt,
      receivedAt: s.receivedAt,
      itemCount: s.itemCount,
      supplier: PurchaseSupplier.fromJson(_map(json['supplier'])),
      warehouse: s.warehouse,
      branch: s.branch,
      earliestDueDate: s.earliestDueDate,
      total: s.total,
      version: json['version'] as int,
      notes: json['notes'] as String?,
      expectedDate: json['expectedDate'] as String?,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      createdBy: ActorRef.fromJson(_map(json['createdBy'])),
      authorizedBy: ActorRef.fromJsonOrNull(json['authorizedBy']),
      closedBy: ActorRef.fromJsonOrNull(json['closedBy']),
      cancelledBy: ActorRef.fromJsonOrNull(json['cancelledBy']),
      closedAt: _dateOrNull(json['closedAt']),
      closeReason: json['closeReason'] as String?,
      cancelledAt: _dateOrNull(json['cancelledAt']),
      cancelReason: json['cancelReason'] as String?,
      header: TicketInfo.fromJson(_map(json['header'])),
      items: [
        for (final i in json['items'] as List<dynamic>)
          PurchaseItemView.fromJson(_map(i)),
      ],
      totals: PurchaseTotals.fromJsonOrNull(json['totals']),
      history: [
        for (final h in json['history'] as List<dynamic>)
          PurchaseHistoryEntry.fromJson(_map(h)),
      ],
      receipts: [
        for (final r in json['receipts'] as List<dynamic>)
          GoodsReceiptView.fromJson(_map(r)),
      ],
    );
  }

  /// Datos vigentes del proveedor (D12), con teléfono y contactos.
  @override
  PurchaseSupplier get supplier => super.supplier as PurchaseSupplier;

  final int version;
  final String? notes;

  /// `YYYY-MM-DD`.
  final String? expectedDate;
  final DateTime updatedAt;
  final ActorRef createdBy;
  final ActorRef? authorizedBy;
  final ActorRef? closedBy;
  final ActorRef? cancelledBy;
  final DateTime? closedAt;
  final String? closeReason;
  final DateTime? cancelledAt;
  final String? cancelReason;

  /// Datos del encabezado (nombre comercial, sucursal, dirección, teléfono).
  final TicketInfo header;
  final List<PurchaseItemView> items;

  /// Solo con `inventory.read_costs`.
  final PurchaseTotals? totals;
  final List<PurchaseHistoryEntry> history;
  final List<GoodsReceiptView> receipts;

  /// Con `inventory.read_costs` (la API manda los totales).
  bool get showsCosts => totals != null;
}

/// Filtros de `GET /purchase-orders`.
class PurchaseOrderFilter {
  const PurchaseOrderFilter({
    this.statuses = const {},
    this.supplierId,
    this.warehouseId,
    this.from,
    this.to,
    this.folio,
    this.origin,
    this.dueStatus,
    this.asOf,
    this.days,
  });

  final Set<PurchaseOrderStatus> statuses;
  final String? supplierId;
  final String? warehouseId;

  /// Instantes (`dayRangeToQuery`).
  final String? from;
  final String? to;
  final String? folio;
  final PurchaseOrderOrigin? origin;
  final DueStatus? dueStatus;

  /// `YYYY-MM-DD` (`localDate`); solo con [dueStatus].
  final String? asOf;

  /// Solo con [DueStatus.dueSoon].
  final int? days;

  Map<String, dynamic> toQuery() {
    final folio = _trimToNull(this.folio);
    return {
      if (statuses.isNotEmpty)
        'status': [
          for (final s in PurchaseOrderStatus.values)
            if (statuses.contains(s)) s.apiValue,
        ].join(','),
      'supplierId': ?supplierId,
      'warehouseId': ?warehouseId,
      'from': ?from,
      'to': ?to,
      'folio': ?folio,
      'origin': ?origin?.apiValue,
      'dueStatus': ?dueStatus?.apiValue,
      if (dueStatus != null) 'asOf': ?asOf,
      if (dueStatus == DueStatus.dueSoon) 'days': ?days,
    };
  }
}

/// Partida capturada (borrador y directa).
class PurchaseLineDraft {
  const PurchaseLineDraft({
    required this.variantId,
    required this.quantity,
    required this.precision,
    required this.unitCost,
    this.taxProfile,
    this.discount,
  });

  final String variantId;
  final Decimal quantity;

  /// Decimales de la unidad (para el texto de la cantidad).
  final int precision;

  /// Sin IVA.
  final Decimal unitCost;

  /// `null`: el del producto.
  final TaxProfile? taxProfile;
  final DiscountInput? discount;

  Map<String, dynamic> toJson() => {
    'variantId': variantId,
    'quantity': quantityToJson(quantity, precision),
    'unitCost': costToJson(unitCost),
    'taxProfile': ?taxProfile?.apiValue,
    'discount': ?discount?.toJson(),
  };
}

/// Alta y edición del borrador (`POST` y `PUT /purchase-orders`).
class PurchaseDraft {
  const PurchaseDraft({
    required this.supplierId,
    required this.warehouseId,
    required this.items,
    this.notes,
    this.expectedDate,
  });

  final String supplierId;
  final String warehouseId;
  final List<PurchaseLineDraft> items;
  final String? notes;

  /// `YYYY-MM-DD`.
  final String? expectedDate;

  Map<String, dynamic> toJson() => {
    'supplierId': supplierId,
    'warehouseId': warehouseId,
    'notes': _trimToNull(notes),
    'expectedDate': expectedDate,
    'items': [for (final i in items) i.toJson()],
  };
}

/// Factura y condición de pago de una recepción. [paymentTerms] `null`: la
/// API usa crédito con los días del proveedor si tiene, si no contado.
/// [creditDays] solo con crédito (`null`: los del proveedor).
class ReceiptTermsDraft {
  const ReceiptTermsDraft({
    this.invoiceFolio,
    this.invoiceDate,
    this.paymentTerms,
    this.creditDays,
  });

  final String? invoiceFolio;

  /// `YYYY-MM-DD`.
  final String? invoiceDate;
  final PaymentTerms? paymentTerms;
  final int? creditDays;

  Map<String, dynamic> toJson() => {
    'invoiceFolio': ?_trimToNull(invoiceFolio),
    'invoiceDate': ?invoiceDate,
    'paymentTerms': ?paymentTerms?.apiValue,
    if (paymentTerms == PaymentTerms.credit) 'creditDays': ?creditDays,
  };
}

/// Cantidad recibida de una partida de la orden.
class ReceiptLineDraft {
  const ReceiptLineDraft({
    required this.itemId,
    required this.quantity,
    required this.precision,
  });

  final String itemId;

  /// 0 ≤ recibida ≤ pendiente.
  final Decimal quantity;
  final int precision;

  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'quantity': quantityToJson(quantity, precision),
  };
}

/// `POST /purchase-orders/:id/receipts` (sin costos: recepción a ciegas).
class ReceiptDraft {
  const ReceiptDraft({
    required this.items,
    this.terms = const ReceiptTermsDraft(),
  });

  final List<ReceiptLineDraft> items;
  final ReceiptTermsDraft terms;

  Map<String, dynamic> toJson() => {
    'items': [for (final i in items) i.toJson()],
    ...terms.toJson(),
  };
}

/// `POST /purchase-orders/direct`: orden y recepción completa en un paso.
class DirectReceiptDraft {
  const DirectReceiptDraft({
    required this.supplierId,
    required this.warehouseId,
    required this.items,
    this.notes,
    this.terms = const ReceiptTermsDraft(),
  });

  final String supplierId;
  final String warehouseId;
  final List<PurchaseLineDraft> items;
  final String? notes;
  final ReceiptTermsDraft terms;

  Map<String, dynamic> toJson() => {
    'supplierId': supplierId,
    'warehouseId': warehouseId,
    'notes': ?_trimToNull(notes),
    'items': [for (final i in items) i.toJson()],
    ...terms.toJson(),
  };
}

/// Respuesta de recibir y de la recepción directa (también en la
/// repetición): el detalle vigente, la recepción y sus movimientos.
class ReceiptOperationResult extends OperationResult<PurchaseOrderDetail> {
  const ReceiptOperationResult({
    required super.document,
    required super.movements,
    required super.balances,
    required this.receiptId,
    required this.receiptFolio,
  });

  factory ReceiptOperationResult.fromJson(Map<String, dynamic> json) {
    final op = OperationResult.fromJson(json, PurchaseOrderDetail.fromJson);
    return ReceiptOperationResult(
      document: op.document,
      movements: op.movements,
      balances: op.balances,
      receiptId: json['receiptId'] as String,
      receiptFolio: json['receiptFolio'] as String,
    );
  }

  final String receiptId;
  final String receiptFolio;
}
