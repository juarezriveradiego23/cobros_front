/// Carrito del POS y su JSON persistido (design §16.3, versión 1). Dart puro:
/// importes y cantidades siempre con [Decimal]. El PIN del supervisor nunca
/// forma parte del carrito.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/tax.dart';

/// Versión de [Cart.toJson]. Un JSON con otra versión se descarta.
const int cartJsonVersion = 1;

enum DiscountType {
  percent,
  amount;

  String get apiValue => name;

  static DiscountType fromApi(String value) => values.byName(value);
}

/// Descuento pedido: porcentaje (0 < p ≤ 100) o monto (> 0), ambos con a lo
/// sumo 2 decimales.
class DiscountInput {
  const DiscountInput(this.type, this.value);

  factory DiscountInput.fromJson(Map<String, dynamic> json) => DiscountInput(
    DiscountType.fromApi(json['type'] as String),
    Decimal.parse(json['value'] as String),
  );

  static DiscountInput? fromJsonOrNull(Object? json) => json == null
      ? null
      : DiscountInput.fromJson(json as Map<String, dynamic>);

  final DiscountType type;
  final Decimal value;

  /// `{ type, value }` con `value` en 2 decimales (`"10.00"`), como lo pide la
  /// API y como se guarda en el carrito.
  Map<String, dynamic> toJson() => {
    'type': type.apiValue,
    'value': value.toStringAsFixed(2),
  };

  @override
  bool operator ==(Object other) =>
      other is DiscountInput && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);

  @override
  String toString() => 'DiscountInput(${type.name}, $value)';
}

/// Partida del carrito con los datos de la variante cuando se agregó.
class CartLine {
  const CartLine({
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.variantName,
    required this.unitSymbol,
    required this.precision,
    required this.allowsFraction,
    required this.unitPrice,
    required this.taxProfile,
    required this.knownOnHand,
    required this.quantity,
    this.stockWarning,
    this.discount,
  });

  factory CartLine.fromJson(Map<String, dynamic> json) => CartLine(
    variantId: json['variantId'] as String,
    sku: json['sku'] as String,
    productName: json['productName'] as String,
    variantName: json['variantName'] as String,
    unitSymbol: json['unitSymbol'] as String,
    precision: json['precision'] as int,
    allowsFraction: json['allowsFraction'] as bool,
    unitPrice: Decimal.parse(json['unitPrice'] as String),
    taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
    knownOnHand: Decimal.parse(json['knownOnHand'] as String),
    stockWarning: json['stockWarning'] as bool?,
    quantity: Decimal.parse(json['quantity'] as String),
    discount: DiscountInput.fromJsonOrNull(json['discount']),
  );

  final String variantId;
  final String sku;
  final String productName;
  final String variantName;
  final String unitSymbol;
  final int precision;
  final bool allowsFraction;

  /// Precio con IVA de la variante (2 decimales).
  final Decimal unitPrice;
  final TaxProfile taxProfile;

  /// Existencia en el almacén de la sesión según la última búsqueda o
  /// cotización.
  final Decimal knownOnHand;

  /// `stockWarning` de la última cotización; `null` si la cantidad cambió
  /// después (mientras sea `null` la app usa `quantity > knownOnHand`).
  final bool? stockWarning;
  final Decimal quantity;
  final DiscountInput? discount;

  /// La partida dejaría la existencia en negativo.
  bool get exceedsStock => stockWarning ?? quantity > knownOnHand;

  CartLine copyWith({
    Decimal? quantity,
    Decimal? unitPrice,
    TaxProfile? taxProfile,
    Decimal? knownOnHand,
    bool? Function()? stockWarning,
    DiscountInput? Function()? discount,
  }) => CartLine(
    variantId: variantId,
    sku: sku,
    productName: productName,
    variantName: variantName,
    unitSymbol: unitSymbol,
    precision: precision,
    allowsFraction: allowsFraction,
    unitPrice: unitPrice ?? this.unitPrice,
    taxProfile: taxProfile ?? this.taxProfile,
    knownOnHand: knownOnHand ?? this.knownOnHand,
    stockWarning: stockWarning == null ? this.stockWarning : stockWarning(),
    quantity: quantity ?? this.quantity,
    discount: discount == null ? this.discount : discount(),
  );

  Map<String, dynamic> toJson() => {
    'variantId': variantId,
    'sku': sku,
    'productName': productName,
    'variantName': variantName,
    'unitSymbol': unitSymbol,
    'precision': precision,
    'allowsFraction': allowsFraction,
    'unitPrice': unitPrice.toStringAsFixed(2),
    'taxProfile': taxProfile.apiValue,
    'knownOnHand': knownOnHand.toString(),
    'stockWarning': stockWarning,
    'quantity': quantity.toStringAsFixed(precision),
    'discount': discount?.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is CartLine &&
      other.variantId == variantId &&
      other.sku == sku &&
      other.productName == productName &&
      other.variantName == variantName &&
      other.unitSymbol == unitSymbol &&
      other.precision == precision &&
      other.allowsFraction == allowsFraction &&
      other.unitPrice == unitPrice &&
      other.taxProfile == taxProfile &&
      other.knownOnHand == knownOnHand &&
      other.stockWarning == stockWarning &&
      other.quantity == quantity &&
      other.discount == discount;

  @override
  int get hashCode => Object.hash(
    variantId,
    sku,
    productName,
    variantName,
    unitSymbol,
    precision,
    allowsFraction,
    unitPrice,
    taxProfile,
    knownOnHand,
    stockWarning,
    quantity,
    discount,
  );
}

class Cart {
  const Cart({this.lines = const [], this.globalDiscount});

  static const Cart empty = Cart();

  /// Lee el JSON de [toJson]. Lanza [FormatException] si la versión no es
  /// [cartJsonVersion] o la forma no es la esperada.
  factory Cart.fromJson(Map<String, dynamic> json) {
    if (json['v'] != cartJsonVersion) {
      throw FormatException('Versión de carrito no admitida: ${json['v']}');
    }
    try {
      return Cart(
        lines: [
          for (final line in json['lines'] as List<dynamic>)
            CartLine.fromJson(line as Map<String, dynamic>),
        ],
        globalDiscount: DiscountInput.fromJsonOrNull(json['globalDiscount']),
      );
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Carrito con forma inválida: $e');
    }
  }

  final List<CartLine> lines;
  final DiscountInput? globalDiscount;

  bool get isEmpty => lines.isEmpty;

  Map<String, dynamic> toJson() => {
    'v': cartJsonVersion,
    'lines': [for (final line in lines) line.toJson()],
    'globalDiscount': globalDiscount?.toJson(),
  };

  @override
  bool operator ==(Object other) {
    if (other is! Cart || other.globalDiscount != globalDiscount) return false;
    if (other.lines.length != lines.length) return false;
    for (var i = 0; i < lines.length; i++) {
      if (other.lines[i] != lines[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(lines), globalDiscount);
}
