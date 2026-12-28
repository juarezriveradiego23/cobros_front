import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

import 'routing_http_adapter.dart';

const String inventoryDate = '2026-12-01T10:00:00.000Z';

const String stockPath = '${InventoryApi.basePath}/stock';

String kardexPath(String variantId, String warehouseId) =>
    '${InventoryApi.basePath}/variants/$variantId/warehouses/$warehouseId/kardex';

String minimumPath(String variantId, String warehouseId) =>
    '${InventoryApi.basePath}/variants/$variantId/warehouses/$warehouseId/minimum';

String variantOptionsPath(String warehouseId) =>
    '${InventoryApi.basePath}/warehouses/$warehouseId/variants';

String productStockPath(String productId) =>
    '${InventoryApi.basePath}/products/$productId/stock';

Map<String, dynamic> warehouseRefJson({
  String id = 'w-1',
  String code = 'principal',
  String name = 'Principal',
  bool isActive = true,
}) => {'id': id, 'code': code, 'name': name, 'isActive': isActive};

Map<String, dynamic> warehouseInfoJson({
  String id = 'w-1',
  String code = 'principal',
  String name = 'Principal',
  bool isActive = true,
  bool isDefault = true,
  String branchId = 'b-1',
}) => {
  ...warehouseRefJson(id: id, code: code, name: name, isActive: isActive),
  'branch': {'id': branchId, 'code': 'matriz', 'name': 'Matriz'},
  'isDefault': isDefault,
  'createdAt': inventoryDate,
  'updatedAt': inventoryDate,
};

Map<String, dynamic> variantRefJson({
  String id = 'v-1',
  String name = 'Única',
  String sku = 'REF-600',
}) => {'id': id, 'name': name, 'sku': sku, 'isActive': true};

Map<String, dynamic> productRefJson({
  String id = 'p-1',
  String name = 'Refresco 600 ml',
}) => {'id': id, 'name': name, 'isActive': true};

Map<String, dynamic> unitJsonOf({String symbol = 'pza', int precision = 0}) => {
  'symbol': symbol,
  'precision': precision,
};

/// Saldo; [costs] agrega `averageCost` y `stockValue` (con
/// `inventory.read_costs`).
Map<String, dynamic> stockEntryJson({
  Map<String, dynamic>? warehouse,
  String onHand = '24',
  String reserved = '0',
  String? available,
  String? minimum = '30',
  bool belowMinimum = true,
  bool costs = false,
  String? averageCost = '10.5714',
  String stockValue = '253.71',
  String? updatedAt = inventoryDate,
}) => {
  'warehouse': warehouse ?? warehouseRefJson(),
  'onHand': onHand,
  'reserved': reserved,
  'available': available ?? onHand,
  'minimum': minimum,
  'belowMinimum': belowMinimum,
  'updatedAt': updatedAt,
  if (costs) 'averageCost': averageCost,
  if (costs) 'stockValue': stockValue,
};

Map<String, dynamic> stockRowJson({
  String inventoryId = 'i-1',
  Map<String, dynamic>? variant,
  Map<String, dynamic>? product,
  Map<String, dynamic>? unit,
  Map<String, dynamic>? warehouse,
  String onHand = '24',
  String? minimum = '30',
  bool belowMinimum = true,
  bool costs = false,
}) => {
  ...stockEntryJson(
    warehouse: warehouse,
    onHand: onHand,
    minimum: minimum,
    belowMinimum: belowMinimum,
    costs: costs,
  ),
  'inventoryId': inventoryId,
  'variant': variant ?? variantRefJson(),
  'product': product ?? productRefJson(),
  'unit': unit ?? unitJsonOf(),
};

Map<String, dynamic> pageJson(
  List<Map<String, dynamic>> items, {
  int? total,
  int page = 1,
  int pageSize = 20,
}) => {
  'items': items,
  'total': total ?? items.length,
  'page': page,
  'pageSize': pageSize,
};

Map<String, dynamic> variantOptionJson({
  String variantId = 'v-1',
  String sku = 'REF-600',
  String productName = 'Refresco 600 ml',
  String symbol = 'pza',
  int precision = 0,
  String onHand = '24',
  String? primaryBarcode = '7501055363063',
}) => {
  'variant': variantRefJson(id: variantId, sku: sku),
  'product': productRefJson(name: productName),
  'unit': unitJsonOf(symbol: symbol, precision: precision),
  'primaryBarcode': primaryBarcode,
  'onHand': onHand,
  'reserved': '0',
  'available': onHand,
};

Map<String, dynamic> kardexEntryJson({
  String id = 'm-1',
  int sequence = 1,
  String type = 'adjustment_in',
  String direction = 'inbound',
  String quantity = '5',
  String onHandAfter = '24',
  Map<String, dynamic>? document = const {
    'type': 'adjustment',
    'id': 'adj-1',
    'folio': 'AJ-000001',
  },
  bool costs = false,
}) => {
  'id': id,
  'sequence': sequence,
  'createdAt': inventoryDate,
  'type': type,
  'direction': direction,
  'quantity': quantity,
  'onHandAfter': onHandAfter,
  'document': document,
  'actor': {'id': 'u-1', 'username': 'admin'},
  if (costs) 'unitCost': '10.5714',
  if (costs) 'averageCostAfter': '10.5714',
};

Map<String, dynamic> kardexPageJson({
  List<Map<String, dynamic>>? items,
  Map<String, dynamic>? balance,
}) => {
  'variant': variantRefJson(),
  'product': productRefJson(),
  'unit': unitJsonOf(),
  'balance': balance ?? stockEntryJson(),
  ...pageJson(items ?? [kardexEntryJson()]),
};

Map<String, dynamic> productStockJson({
  String productId = 'p-1',
  List<Map<String, dynamic>>? warehouses,
}) => {
  'product': productRefJson(id: productId),
  'unit': unitJsonOf(),
  'variants': [
    {
      'variant': variantRefJson(),
      'warehouses': warehouses ?? [stockEntryJson()],
    },
  ],
};

Map<String, dynamic> adjustmentItemJson({
  String id = 'ai-1',
  int line = 1,
  Map<String, dynamic>? variant,
  String symbol = 'pza',
  int precision = 0,
  String? direction,
  String? quantity,
  String? countedQuantity,
  String? expectedQuantity,
  String? difference,
  String? currentOnHand,
  String? onHandAfter,
}) => {
  'id': id,
  'line': line,
  'variant': variant ?? variantRefJson(),
  'product': productRefJson(),
  'unit': unitJsonOf(symbol: symbol, precision: precision),
  'direction': direction,
  'quantity': quantity,
  'countedQuantity': countedQuantity,
  'expectedQuantity': expectedQuantity,
  'difference': difference,
  'currentOnHand': currentOnHand,
  'onHandAfter': onHandAfter,
};

Map<String, dynamic> adjustmentJson({
  String id = 'adj-1',
  String folio = 'AJ-000001',
  String reason = 'correction',
  String status = 'draft',
  List<Map<String, dynamic>>? items,
  String? notes,
}) {
  final list =
      items ??
      [
        adjustmentItemJson(
          direction: 'inbound',
          quantity: '1',
          currentOnHand: '24',
        ),
      ];
  return {
    'id': id,
    'folio': folio,
    'warehouse': warehouseRefJson(),
    'reason': reason,
    'status': status,
    'itemCount': list.length,
    'createdBy': {'id': 'u-1', 'username': 'admin'},
    'createdAt': inventoryDate,
    'appliedAt': status == 'applied' ? inventoryDate : null,
    'notes': notes,
    'appliedBy': status == 'applied'
        ? {'id': 'u-1', 'username': 'admin'}
        : null,
    'cancelledBy': status == 'cancelled'
        ? {'id': 'u-1', 'username': 'admin'}
        : null,
    'cancelledAt': status == 'cancelled' ? inventoryDate : null,
    'updatedAt': inventoryDate,
    'items': list,
  };
}

Map<String, dynamic> transferItemJson({
  String id = 'ti-1',
  int line = 1,
  Map<String, dynamic>? variant,
  String symbol = 'pza',
  int precision = 0,
  String quantity = '5',
  String? receivedQuantity,
  String? shortageQuantity,
}) => {
  'id': id,
  'line': line,
  'variant': variant ?? variantRefJson(),
  'product': productRefJson(),
  'unit': unitJsonOf(symbol: symbol, precision: precision),
  'quantity': quantity,
  'receivedQuantity': receivedQuantity,
  'shortageQuantity': shortageQuantity,
};

Map<String, dynamic> transferJson({
  String id = 'tr-1',
  String folio = 'TR-000001',
  String status = 'sent',
  List<Map<String, dynamic>>? items,
}) {
  final list = items ?? [transferItemJson()];
  return {
    'id': id,
    'folio': folio,
    'source': warehouseRefJson(),
    'destination': warehouseRefJson(id: 'w-2', code: 'bodega', name: 'Bodega'),
    'status': status,
    'itemCount': list.length,
    'createdBy': {'id': 'u-1', 'username': 'admin'},
    'createdAt': inventoryDate,
    'sentAt': status == 'sent' || status == 'received' ? inventoryDate : null,
    'receivedAt': status == 'received' ? inventoryDate : null,
    'notes': null,
    'sentBy': null,
    'receivedBy': null,
    'cancelledBy': null,
    'cancelledAt': null,
    'updatedAt': inventoryDate,
    'items': list,
  };
}

/// `OperationResult` sin movimientos de ejemplo.
Map<String, dynamic> operationJson(
  Map<String, dynamic> document, {
  List<Map<String, dynamic>> movements = const [],
  List<Map<String, dynamic>> balances = const [],
}) => {'document': document, 'movements': movements, 'balances': balances};

Map<String, dynamic> errorJson(
  int statusCode,
  String errorCode,
  String message, {
  Map<String, Object?> extra = const {},
}) => {
  'statusCode': statusCode,
  'error': 'Error',
  'message': message,
  'errorCode': errorCode,
  ...extra,
};

/// APIs reales de inventario sobre un [RoutingHttpAdapter], con claves de
/// idempotencia `key-1`, `key-2`, … Las respuestas se registran en
/// [adapter]; `GET /warehouses` responde un almacén activo por defecto.
class FakeInventoryBackend {
  FakeInventoryBackend() {
    dio.httpClientAdapter = adapter;
    adapter.on(
      'GET',
      WarehousesApi.path,
      (_) => FakeResponse(200, [
        warehouseInfoJson(),
        warehouseInfoJson(
          id: 'w-2',
          code: 'bodega',
          name: 'Bodega',
          isDefault: false,
        ),
      ]),
    );
  }

  final RoutingHttpAdapter adapter = RoutingHttpAdapter();
  final Dio dio = createDio('http://api.test');

  /// Claves entregadas por el generador, en orden.
  final List<String> keys = [];

  String nextKey() {
    final key = 'key-${keys.length + 1}';
    keys.add(key);
    return key;
  }

  List<Override> get overrides => [
    inventoryApiProvider.overrideWithValue(InventoryApi(dio)),
    adjustmentsApiProvider.overrideWithValue(AdjustmentsApi(dio)),
    transfersApiProvider.overrideWithValue(TransfersApi(dio)),
    warehousesApiProvider.overrideWithValue(WarehousesApi(dio)),
    operationKeyGeneratorProvider.overrideWithValue(nextKey),
  ];
}
