import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/purchases/data/purchases_api.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_providers.dart';

import 'fake_inventory_api.dart';
import 'fake_suppliers_api.dart';
import 'routing_http_adapter.dart';

/// Respuestas de ejemplo de compras: la orden del seed de `demo-b`
/// (OC-MATRIZ-000001, 4 pza de DEMOB-PIN-BL a 310.0000 con IVA 16 %:
/// neto 1,240.00, IVA 198.40, total 1,438.40). Con [costs] `false` se omiten
/// las claves † (sin `inventory.read_costs`).
const String purchaseDate = '2026-12-29T18:30:00.000Z';

String purchaseOrderPath(String id) => '${PurchasesApi.path}/$id';
String purchaseAuthorizePath(String id) => '${PurchasesApi.path}/$id/authorize';
String purchaseClosePath(String id) => '${PurchasesApi.path}/$id/close';
String purchaseCancelPath(String id) => '${PurchasesApi.path}/$id/cancel';
String purchaseReceiptsPath(String id) => '${PurchasesApi.path}/$id/receipts';

Map<String, dynamic> purchaseTotalsJson({
  String subtotal = '1240.00',
  String discountTotal = '0.00',
  String taxTotal = '198.40',
  String total = '1438.40',
  List<Map<String, dynamic>>? taxDetails,
}) => {
  'subtotal': subtotal,
  'discountTotal': discountTotal,
  'taxTotal': taxTotal,
  'total': total,
  'taxDetails':
      taxDetails ??
      [
        {
          'taxProfile': 'IVA_16',
          'taxRate': '0.16',
          'base': '1240.00',
          'tax': '198.40',
        },
      ],
};

Map<String, dynamic> purchaseItemJson({
  String id = 'pi-1',
  int line = 1,
  String variantId = 'v-pin',
  String sku = 'DEMOB-PIN-BL',
  String productName = 'Pinza de electricista',
  String variantName = 'Única',
  String symbol = 'pza',
  int precision = 0,
  bool isActive = true,
  String quantity = '4',
  String receivedQuantity = '0',
  String? pendingQuantity,
  String? notReceivedQuantity,
  String taxProfile = 'IVA_16',
  String taxRate = '0.16',
  bool costs = true,
  String unitCost = '310.0000',
  Map<String, dynamic>? discount,
  String grossAmount = '1240.00',
  String discountAmount = '0.00',
  String netAmount = '1240.00',
  String taxAmount = '198.40',
  String totalAmount = '1438.40',
  String? inventoryUnitCost,
}) => {
  'id': id,
  'line': line,
  'variantId': variantId,
  'productId': 'p-$variantId',
  'sku': sku,
  'productName': productName,
  'variantName': variantName,
  'unit': {'code': symbol, 'symbol': symbol, 'precision': precision},
  'isActive': isActive,
  'quantity': quantity,
  'receivedQuantity': receivedQuantity,
  'pendingQuantity': pendingQuantity ?? quantity,
  'notReceivedQuantity': notReceivedQuantity,
  'taxProfile': taxProfile,
  'taxRate': taxRate,
  if (costs) ...{
    'unitCost': unitCost,
    'discount': discount,
    'grossAmount': grossAmount,
    'discountAmount': discountAmount,
    'netAmount': netAmount,
    'taxAmount': taxAmount,
    'totalAmount': totalAmount,
    'inventoryUnitCost': inventoryUnitCost ?? unitCost,
  },
};

Map<String, dynamic> goodsReceiptJson({
  String id = 'gr-1',
  String folio = 'RC-MATRIZ-000001',
  String itemId = 'pi-1',
  String quantity = '2',
  bool costs = true,
}) => {
  'id': id,
  'folio': folio,
  'receivedOn': '2026-12-30',
  'createdAt': purchaseDate,
  'createdBy': {'id': 'u-almacen', 'username': 'qa-almacen'},
  'invoiceFolio': null,
  'invoiceDate': null,
  'paymentTerms': 'credit',
  'creditDays': 30,
  'dueDate': '2027-01-29',
  'paymentStatus': 'pending',
  'items': [
    {
      'itemId': itemId,
      'line': 1,
      'quantity': quantity,
      if (costs) ...{
        'unitCost': '310.0000',
        'grossAmount': '620.00',
        'discountAmount': '0.00',
        'netAmount': '620.00',
        'taxAmount': '99.20',
        'totalAmount': '719.20',
      },
    },
  ],
  if (costs)
    'totals': purchaseTotalsJson(
      subtotal: '620.00',
      taxTotal: '99.20',
      total: '719.20',
      taxDetails: [
        {
          'taxProfile': 'IVA_16',
          'taxRate': '0.16',
          'base': '620.00',
          'tax': '99.20',
        },
      ],
    ),
};

Map<String, dynamic> purchaseSupplierJson({
  String? phone = '8112345678',
  List<Map<String, dynamic>>? contacts,
}) => {
  'id': 'sup-1',
  'legalName': 'Ferretería Mayorista del Norte, S.A. de C.V.',
  'tradeName': 'Mayorista del Norte',
  'rfc': 'FMN020202CD2',
  'phone': phone,
  'email': null,
  'creditDays': 30,
  'isActive': true,
  'contacts': contacts ?? [supplierContactJson()],
};

Map<String, dynamic> purchaseOrderSummaryJson({
  String id = 'po-1',
  String folio = 'OC-MATRIZ-000001',
  String status = 'draft',
  String origin = 'normal',
  int itemCount = 1,
  String? earliestDueDate,
  bool costs = true,
  String total = '1438.40',
}) => {
  'id': id,
  'folio': folio,
  'status': status,
  'origin': origin,
  'createdAt': purchaseDate,
  'authorizedAt': status == 'draft' ? null : purchaseDate,
  'receivedAt': status == 'received' ? purchaseDate : null,
  'itemCount': itemCount,
  'supplier': {
    'id': 'sup-1',
    'legalName': 'Ferretería Mayorista del Norte, S.A. de C.V.',
    'tradeName': 'Mayorista del Norte',
  },
  'warehouse': warehouseRefJson(),
  'branch': {'id': 'b-1', 'code': 'matriz', 'name': 'Matriz'},
  'earliestDueDate': earliestDueDate,
  if (costs) 'total': total,
};

Map<String, dynamic> purchaseOrderDetailJson({
  String id = 'po-1',
  String folio = 'OC-MATRIZ-000001',
  String status = 'draft',
  String origin = 'normal',
  int version = 1,
  bool costs = true,
  List<Map<String, dynamic>>? items,
  Map<String, dynamic>? totals,
  Map<String, dynamic>? supplier,
  List<Map<String, dynamic>> receipts = const [],
  String? notes,
  String? expectedDate,
}) {
  final list = items ?? [purchaseItemJson(costs: costs)];
  final authorized = status != 'draft';
  return {
    ...purchaseOrderSummaryJson(
      id: id,
      folio: folio,
      status: status,
      origin: origin,
      itemCount: list.length,
      costs: costs,
    ),
    'version': version,
    'notes': notes,
    'expectedDate': expectedDate,
    'updatedAt': purchaseDate,
    'supplier': supplier ?? purchaseSupplierJson(),
    'createdBy': {'id': 'u-almacen', 'username': 'qa-almacen'},
    'authorizedBy': authorized && status != 'cancelled'
        ? {'id': 'u-gerente', 'username': 'qa-gerente'}
        : null,
    'closedBy': null,
    'cancelledBy': status == 'cancelled'
        ? {'id': 'u-gerente', 'username': 'qa-gerente'}
        : null,
    'closedAt': null,
    'closeReason': null,
    'cancelledAt': status == 'cancelled' ? purchaseDate : null,
    'cancelReason': status == 'cancelled' ? 'El proveedor no surte' : null,
    'header': {
      'tradeName': 'Ferretería Demo B',
      'footer': null,
      'branchName': 'Matriz',
      'address': 'Av. Juárez 10, Centro',
      'phone': '55 1234 5678',
    },
    'items': list,
    if (costs) 'totals': totals ?? purchaseTotalsJson(),
    'history': [
      {
        'fromStatus': null,
        'status': 'draft',
        'at': purchaseDate,
        'actor': {'id': 'u-almacen', 'username': 'qa-almacen'},
        'reason': null,
        'receipt': null,
      },
    ],
    'receipts': receipts,
  };
}

/// Respuesta de recibir o de la recepción directa.
Map<String, dynamic> receiptOperationJson({
  Map<String, dynamic>? document,
  String receiptId = 'gr-1',
  String receiptFolio = 'RC-MATRIZ-000001',
  bool costs = true,
}) => {
  'document':
      document ??
      purchaseOrderDetailJson(
        status: 'partially_received',
        costs: costs,
        items: [
          purchaseItemJson(
            receivedQuantity: '2',
            pendingQuantity: '2',
            costs: costs,
          ),
        ],
        receipts: [goodsReceiptJson(costs: costs)],
      ),
  'receiptId': receiptId,
  'receiptFolio': receiptFolio,
  'movements': [
    {
      'id': 'm-9',
      'variantId': 'v-pin',
      'warehouseId': 'w-1',
      'sequence': 9,
      'type': 'purchase_receipt',
      'quantity': '2',
      'onHandAfter': '8',
      'line': 1,
      if (costs) 'unitCost': '310.0000',
      if (costs) 'averageCostAfter': '310.0000',
    },
  ],
  'balances': [
    {
      'variantId': 'v-pin',
      'warehouseId': 'w-1',
      'onHand': '8',
      if (costs) 'averageCost': '310.0000',
    },
  ],
};

/// Opción de variante de compra: DEMOB-PIN-BL en `w-1` con IVA 16 %.
Map<String, dynamic> purchaseVariantOptionJson({
  String variantId = 'v-pin',
  String sku = 'DEMOB-PIN-BL',
  String productName = 'Pinza de electricista',
  String symbol = 'pza',
  int precision = 0,
  String? taxProfile = 'IVA_16',
}) => {
  ...variantOptionJson(
    variantId: variantId,
    sku: sku,
    productName: productName,
    symbol: symbol,
    precision: precision,
    onHand: '6',
  ),
  'variant': variantRefJson(id: variantId, name: 'Única', sku: sku),
  'taxProfile': taxProfile,
};

/// [PurchasesApi] real sobre un [RoutingHttpAdapter]; `GET` del listado y
/// del detalle de `po-1` responden la orden de ejemplo en borrador. El mismo
/// adaptador atiende proveedores (`GET /suppliers` y `sup-1`), almacenes
/// (`w-1` Principal de `b-1`) y las variantes de `w-1`, así que [overrides]
/// cubre las pantallas de compras sin otro backend.
class FakePurchasesBackend {
  FakePurchasesBackend() {
    dio.httpClientAdapter = adapter;
    adapter
      ..on(
        'GET',
        PurchasesApi.path,
        (_) => FakeResponse(200, pageJson([purchaseOrderSummaryJson()])),
      )
      ..on(
        'GET',
        purchaseOrderPath('po-1'),
        (_) => FakeResponse(200, purchaseOrderDetailJson()),
      )
      ..on(
        'GET',
        SuppliersApi.path,
        (_) => FakeResponse(200, pageJson([supplierSummaryJson()])),
      )
      ..on(
        'GET',
        supplierPath('sup-1'),
        (_) => FakeResponse(200, supplierDetailJson()),
      )
      ..on(
        'GET',
        WarehousesApi.path,
        (_) => FakeResponse(200, [warehouseInfoJson()]),
      )
      ..on(
        'GET',
        variantOptionsPath('w-1'),
        (_) => FakeResponse(200, pageJson([purchaseVariantOptionJson()])),
      );
  }

  final RoutingHttpAdapter adapter = RoutingHttpAdapter();
  final Dio dio = createDio('http://api.test');

  late final PurchasesApi api = PurchasesApi(dio);

  /// Claves entregadas por el generador, en orden.
  final List<String> keys = [];

  String nextKey() {
    final key = 'key-${keys.length + 1}';
    keys.add(key);
    return key;
  }

  List<Override> get overrides => [
    purchasesApiProvider.overrideWithValue(api),
    suppliersApiProvider.overrideWithValue(SuppliersApi(dio)),
    inventoryApiProvider.overrideWithValue(InventoryApi(dio)),
    warehousesApiProvider.overrideWithValue(WarehousesApi(dio)),
    operationKeyGeneratorProvider.overrideWithValue(nextKey),
  ];
}
