/// Modelos del POS (`/api/v1/pos`, `/api/v1/payment-methods`) y de la
/// cotización (design §5.5, §15.1). Dart puro: importes y cantidades son
/// [Decimal].
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// Código que se busca con `GET /pos/variants/by-code/:code` (código de
/// barras o SKU); mismo patrón que `POS_LOOKUP_CODE` de la API. Un texto que
/// no lo cumple se busca por texto.
final RegExp posLookupCode = RegExp(r'^[A-Za-z0-9._-]{1,40}$');

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

/// `GET /pos/settings`.
class PosSettings {
  const PosSettings({
    required this.allowNegativeStock,
    required this.discountLimitPercent,
    required this.canAuthorizeDiscount,
  });

  factory PosSettings.fromJson(Map<String, dynamic> json) => PosSettings(
    allowNegativeStock: json['allowNegativeStock'] as bool,
    discountLimitPercent: moneyFromJson(json['discountLimitPercent']),
    canAuthorizeDiscount: json['canAuthorizeDiscount'] as bool,
  );

  final bool allowNegativeStock;

  /// Porcentaje (`10.00`).
  final Decimal discountLimitPercent;

  /// El usuario tiene `sales.authorize_discount`.
  final bool canAuthorizeDiscount;
}

/// Fila de `GET /payment-methods` (activas, en su orden).
class PaymentMethodInfo {
  const PaymentMethodInfo({required this.code, required this.name});

  factory PaymentMethodInfo.fromJson(Map<String, dynamic> json) =>
      PaymentMethodInfo(
        code: json['code'] as String,
        name: json['name'] as String,
      );

  final String code;
  final String name;
}

/// Unidad de una partida: código, símbolo y decimales.
class PosUnit {
  const PosUnit({
    required this.code,
    required this.symbol,
    required this.precision,
    this.allowsFraction,
  });

  factory PosUnit.fromJson(Map<String, dynamic> json) => PosUnit(
    code: json['code'] as String,
    symbol: json['symbol'] as String,
    precision: json['precision'] as int,
    allowsFraction: json['allowsFraction'] as bool?,
  );

  final String code;
  final String symbol;
  final int precision;

  /// Solo en la búsqueda del POS (no en la cotización).
  final bool? allowsFraction;

  /// [formatQuantity] con la precisión y el símbolo.
  String format(Decimal q) => formatQuantity(q, precision, symbol: symbol);
}

/// Variante vendible (`GET /pos/variants` y `by-code`).
class PosVariant {
  const PosVariant({
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.variantName,
    required this.unit,
    required this.onHand,
    this.primaryBarcode,
    this.price,
    this.taxProfile,
  });

  factory PosVariant.fromJson(Map<String, dynamic> json) => PosVariant(
    variantId: json['variantId'] as String,
    sku: json['sku'] as String,
    productName: json['productName'] as String,
    variantName: json['variantName'] as String,
    unit: PosUnit.fromJson(_map(json['unit'])),
    primaryBarcode: json['primaryBarcode'] as String?,
    price: json['price'] == null ? null : moneyFromJson(json['price']),
    taxProfile: json['taxProfile'] == null
        ? null
        : TaxProfile.fromApi(json['taxProfile'] as String),
    onHand: quantityFromJson(json['onHand']),
  );

  final String variantId;
  final String sku;
  final String productName;
  final String variantName;
  final PosUnit unit;
  final String? primaryBarcode;

  /// `null`: sin precio vigente, no se puede vender.
  final Decimal? price;
  final TaxProfile? taxProfile;

  /// Existencia en el almacén de la sesión (puede ser negativa).
  final Decimal onHand;

  bool get sellable => price != null && taxProfile != null;

  /// Partida nueva del carrito con [quantity]. Exige [sellable].
  CartLine toCartLine(Decimal quantity) => CartLine(
    variantId: variantId,
    sku: sku,
    productName: productName,
    variantName: variantName,
    unitSymbol: unit.symbol,
    precision: unit.precision,
    allowsFraction: unit.allowsFraction ?? unit.precision > 0,
    unitPrice: price!,
    taxProfile: taxProfile!,
    knownOnHand: onHand,
    quantity: quantity,
  );
}

typedef PosVariantPage = InventoryPage<PosVariant>;

/// Descuento con su importe calculado (`{ type, value, amount }`).
class DiscountView {
  const DiscountView({
    required this.type,
    required this.value,
    required this.amount,
  });

  factory DiscountView.fromJson(Map<String, dynamic> json) => DiscountView(
    type: DiscountType.fromApi(json['type'] as String),
    value: moneyFromJson(json['value']),
    amount: moneyFromJson(json['amount']),
  );

  static DiscountView? fromJsonOrNull(Object? json) =>
      json == null ? null : DiscountView.fromJson(_map(json));

  final DiscountType type;
  final Decimal value;
  final Decimal amount;
}

/// Renglón del desglose de IVA por perfil.
class TaxDetail {
  const TaxDetail({
    required this.taxProfile,
    required this.taxRate,
    required this.baseAmount,
    required this.taxAmount,
  });

  factory TaxDetail.fromJson(Map<String, dynamic> json) => TaxDetail(
    taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
    taxRate: Decimal.parse(json['taxRate'] as String),
    baseAmount: moneyFromJson(json['baseAmount']),
    taxAmount: moneyFromJson(json['taxAmount']),
  );

  final TaxProfile taxProfile;

  /// Fracción (`0.16`).
  final Decimal taxRate;
  final Decimal baseAmount;
  final Decimal taxAmount;
}

/// Costo de una partida vendida: `costed` salió con costo; `resolved` salió
/// sin costo y las entradas lo costearon; `partial` y `pending` aún no;
/// `cancelled` salió sin costo y la venta se canceló (ya no está pendiente).
enum LineCostStatus {
  costed('costed'),
  resolved('resolved'),
  partial('partial'),
  pending('pending'),
  cancelled('cancelled');

  const LineCostStatus(this.apiValue);

  final String apiValue;

  /// `null` si falta (sin `inventory.read_costs`) o es desconocido.
  static LineCostStatus? fromApiOrNull(Object? value) {
    for (final s in values) {
      if (s.apiValue == value) return s;
    }
    return null;
  }

  /// Sin costo todavía (se muestra como pendiente, nunca como 0).
  bool get isPending => this == partial || this == pending;
}

/// Partida de la cotización y del detalle de venta. [onHand] solo viene en
/// la cotización; [unitCost] y [costStatus] solo en el detalle con
/// `inventory.read_costs`.
class QuoteLine {
  const QuoteLine({
    required this.line,
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.variantName,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.taxProfile,
    required this.taxRate,
    required this.grossAmount,
    required this.globalDiscountAmount,
    required this.totalAmount,
    required this.baseAmount,
    required this.taxAmount,
    required this.stockWarning,
    this.lineDiscount,
    this.onHand,
    this.unitCost,
    this.costStatus,
  });

  factory QuoteLine.fromJson(Map<String, dynamic> json) => QuoteLine(
    line: json['line'] as int,
    variantId: json['variantId'] as String,
    sku: json['sku'] as String,
    productName: json['productName'] as String,
    variantName: json['variantName'] as String,
    unit: PosUnit.fromJson(_map(json['unit'])),
    quantity: quantityFromJson(json['quantity']),
    unitPrice: moneyFromJson(json['unitPrice']),
    taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
    taxRate: Decimal.parse(json['taxRate'] as String),
    grossAmount: moneyFromJson(json['grossAmount']),
    lineDiscount: DiscountView.fromJsonOrNull(json['lineDiscount']),
    globalDiscountAmount: moneyFromJson(json['globalDiscountAmount']),
    totalAmount: moneyFromJson(json['totalAmount']),
    baseAmount: moneyFromJson(json['baseAmount']),
    taxAmount: moneyFromJson(json['taxAmount']),
    onHand: decimalOrNull(json['onHand']),
    stockWarning: json['stockWarning'] as bool,
    unitCost: decimalOrNull(json['unitCost']),
    costStatus: LineCostStatus.fromApiOrNull(json['costStatus']),
  );

  final int line;
  final String variantId;
  final String sku;
  final String productName;
  final String variantName;
  final PosUnit unit;
  final Decimal quantity;
  final Decimal unitPrice;
  final TaxProfile taxProfile;
  final Decimal taxRate;
  final Decimal grossAmount;
  final DiscountView? lineDiscount;
  final Decimal globalDiscountAmount;
  final Decimal totalAmount;
  final Decimal baseAmount;
  final Decimal taxAmount;
  final Decimal? onHand;

  /// Cotización: `quantity > onHand`. Detalle: la existencia quedó negativa.
  final bool stockWarning;

  /// Costo efectivo: el de la salida o el resuelto; `null` si falta costear.
  final Decimal? unitCost;
  final LineCostStatus? costStatus;
}

/// `POST /pos/quote` y el `quote` del 409 `total_mismatch`.
class Quote {
  const Quote({
    required this.lines,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.taxDetails,
    required this.maxDiscountPercent,
    required this.discountLimitPercent,
    required this.requiresAuthorization,
    required this.allowNegativeStock,
    this.globalDiscount,
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    lines: [
      for (final l in json['lines'] as List<dynamic>)
        QuoteLine.fromJson(_map(l)),
    ],
    subtotal: moneyFromJson(json['subtotal']),
    globalDiscount: DiscountView.fromJsonOrNull(json['globalDiscount']),
    discountTotal: moneyFromJson(json['discountTotal']),
    taxTotal: moneyFromJson(json['taxTotal']),
    total: moneyFromJson(json['total']),
    taxDetails: [
      for (final t in json['taxDetails'] as List<dynamic>)
        TaxDetail.fromJson(_map(t)),
    ],
    maxDiscountPercent: moneyFromJson(json['maxDiscountPercent']),
    discountLimitPercent: moneyFromJson(json['discountLimitPercent']),
    requiresAuthorization: json['requiresAuthorization'] as bool,
    allowNegativeStock: json['allowNegativeStock'] as bool,
  );

  final List<QuoteLine> lines;
  final Decimal subtotal;
  final DiscountView? globalDiscount;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;
  final List<TaxDetail> taxDetails;
  final Decimal maxDiscountPercent;
  final Decimal discountLimitPercent;

  /// Ya considera si el usuario puede autorizar descuentos.
  final bool requiresAuthorization;
  final bool allowNegativeStock;
}

/// `items` y `globalDiscount` de `POST /pos/quote` y `POST /sales`.
Map<String, dynamic> cartRequestJson(Cart cart) => {
  'items': [
    for (final line in cart.lines)
      {
        'variantId': line.variantId,
        'quantity': quantityToJson(line.quantity, line.precision),
        if (line.discount != null) 'discount': line.discount!.toJson(),
      },
  ],
  if (cart.globalDiscount != null)
    'globalDiscount': cart.globalDiscount!.toJson(),
};
