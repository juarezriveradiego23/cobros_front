import 'package:cobros_front/features/pos/data/pos_api.dart';

/// Respuestas de ejemplo del POS (`/api/v1/pos`, `/api/v1/payment-methods`).
/// Los importes del carrito de ejemplo son los del caso A de
/// `test/fixtures/sale_cases.json` (total 252.40).

const String posSettingsPath = '${PosApi.path}/settings';
const String posVariantsPath = '${PosApi.path}/variants';
const String posQuotePath = '${PosApi.path}/quote';

String posByCodePath(String code) =>
    '$posVariantsPath/by-code/${Uri.encodeComponent(code)}';

Map<String, dynamic> posSettingsJson({
  bool allowNegativeStock = true,
  String discountLimitPercent = '10.00',
  bool canAuthorizeDiscount = false,
}) => {
  'allowNegativeStock': allowNegativeStock,
  'discountLimitPercent': discountLimitPercent,
  'canAuthorizeDiscount': canAuthorizeDiscount,
};

List<Map<String, dynamic>> paymentMethodsJson() => [
  {'code': 'cash', 'name': 'Efectivo'},
  {'code': 'card', 'name': 'Tarjeta'},
  {'code': 'transfer', 'name': 'Transferencia'},
];

Map<String, dynamic> posUnitJson({
  String code = 'pza',
  String symbol = 'pza',
  int precision = 0,
  bool? allowsFraction,
}) => {
  'code': code,
  'symbol': symbol,
  'precision': precision,
  'allowsFraction': ?allowsFraction,
};

Map<String, dynamic> posVariantJson({
  String variantId = 'v-1',
  String sku = 'REF-600',
  String productName = 'Refresco 600 ml',
  String variantName = 'Única',
  Map<String, dynamic>? unit,
  String? primaryBarcode = '7501055363063',
  String? price = '116.00',
  String? taxProfile = 'IVA_16',
  String onHand = '24',
}) => {
  'variantId': variantId,
  'sku': sku,
  'productName': productName,
  'variantName': variantName,
  'unit': unit ?? posUnitJson(allowsFraction: false),
  'primaryBarcode': primaryBarcode,
  'price': price,
  'taxProfile': price == null ? null : taxProfile,
  'onHand': onHand,
};

/// Partida de cotización (o de detalle con [onHand] `null`).
Map<String, dynamic> quoteLineJson({
  int line = 1,
  String variantId = 'v-1',
  String sku = 'REF-600',
  String productName = 'Refresco 600 ml',
  String variantName = 'Única',
  Map<String, dynamic>? unit,
  String quantity = '2',
  String unitPrice = '116.00',
  String taxProfile = 'IVA_16',
  String taxRate = '0.16',
  String grossAmount = '232.00',
  Map<String, dynamic>? lineDiscount = const {
    'type': 'percent',
    'value': '10.00',
    'amount': '23.20',
  },
  String globalDiscountAmount = '10.44',
  String totalAmount = '198.36',
  String baseAmount = '171.00',
  String taxAmount = '27.36',
  String? onHand = '24',
  bool stockWarning = false,
}) => {
  'line': line,
  'variantId': variantId,
  'sku': sku,
  'productName': productName,
  'variantName': variantName,
  'unit': unit ?? posUnitJson(),
  'quantity': quantity,
  'unitPrice': unitPrice,
  'taxProfile': taxProfile,
  'taxRate': taxRate,
  'grossAmount': grossAmount,
  'lineDiscount': lineDiscount,
  'globalDiscountAmount': globalDiscountAmount,
  'totalAmount': totalAmount,
  'baseAmount': baseAmount,
  'taxAmount': taxAmount,
  'onHand': ?onHand,
  'stockWarning': stockWarning,
};

/// Las tres partidas del caso A ([onHand] `null` para el detalle de venta).
List<Map<String, dynamic>> caseALinesJson({String? onHand = '24'}) => [
  quoteLineJson(onHand: onHand),
  quoteLineJson(
    line: 2,
    variantId: 'v-2',
    sku: 'FRI-KG',
    productName: 'Frijol',
    variantName: 'Granel',
    unit: posUnitJson(code: 'kg', symbol: 'kg', precision: 3),
    quantity: '1.250',
    unitPrice: '25.50',
    taxProfile: 'IVA_0',
    taxRate: '0.00',
    grossAmount: '31.88',
    lineDiscount: null,
    globalDiscountAmount: '1.59',
    totalAmount: '30.29',
    baseAmount: '30.29',
    taxAmount: '0.00',
    onHand: onHand == null ? null : '0.500',
    stockWarning: true,
  ),
  quoteLineJson(
    line: 3,
    variantId: 'v-3',
    sku: 'GAL-1',
    productName: 'Galletas',
    variantName: 'Paquete',
    quantity: '3',
    unitPrice: '10.00',
    taxProfile: 'IVA_8',
    taxRate: '0.08',
    grossAmount: '30.00',
    lineDiscount: const {'type': 'amount', 'value': '5.00', 'amount': '5.00'},
    globalDiscountAmount: '1.25',
    totalAmount: '23.75',
    baseAmount: '21.99',
    taxAmount: '1.76',
    onHand: onHand,
  ),
];

List<Map<String, dynamic>> caseATaxDetailsJson() => [
  {
    'taxProfile': 'IVA_16',
    'taxRate': '0.16',
    'baseAmount': '171.00',
    'taxAmount': '27.36',
  },
  {
    'taxProfile': 'IVA_8',
    'taxRate': '0.08',
    'baseAmount': '21.99',
    'taxAmount': '1.76',
  },
  {
    'taxProfile': 'IVA_0',
    'taxRate': '0.00',
    'baseAmount': '30.29',
    'taxAmount': '0.00',
  },
];

/// Cotización del caso A.
Map<String, dynamic> quoteJson({
  List<Map<String, dynamic>>? lines,
  String total = '252.40',
  bool requiresAuthorization = false,
  bool allowNegativeStock = true,
}) => {
  'lines': lines ?? caseALinesJson(),
  'subtotal': '293.88',
  'globalDiscount': {'type': 'percent', 'value': '5.00', 'amount': '13.28'},
  'discountTotal': '41.48',
  'taxTotal': '29.12',
  'total': total,
  'taxDetails': caseATaxDetailsJson(),
  'maxDiscountPercent': '20.83',
  'discountLimitPercent': '10.00',
  'requiresAuthorization': requiresAuthorization,
  'allowNegativeStock': allowNegativeStock,
};
