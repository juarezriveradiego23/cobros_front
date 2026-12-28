import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';

final inventoryApiProvider = Provider<InventoryApi>(
  (ref) => InventoryApi(ref.watch(dioProvider)),
);

final adjustmentsApiProvider = Provider<AdjustmentsApi>(
  (ref) => AdjustmentsApi(ref.watch(dioProvider)),
);

final transfersApiProvider = Provider<TransfersApi>(
  (ref) => TransfersApi(ref.watch(dioProvider)),
);

final warehousesApiProvider = Provider<WarehousesApi>(
  (ref) => WarehousesApi(ref.watch(dioProvider)),
);

/// Almacenes activos para filtros y formularios.
final activeWarehousesProvider =
    FutureProvider.autoDispose<List<WarehouseInfo>>(
      (ref) => ref.watch(warehousesApiProvider).list(),
    );

/// Existencias de un producto por variante y almacén (detalle de producto).
final productStockProvider = FutureProvider.autoDispose
    .family<ProductStock, String>(
      (ref, productId) =>
          ref.watch(inventoryApiProvider).productStock(productId),
    );

final adjustmentDetailProvider = FutureProvider.autoDispose
    .family<AdjustmentDetail, String>(
      (ref, id) => ref.watch(adjustmentsApiProvider).get(id),
    );

final transferDetailProvider = FutureProvider.autoDispose
    .family<TransferDetail, String>(
      (ref, id) => ref.watch(transfersApiProvider).get(id),
    );

/// Genera la clave de idempotencia de un comando (UUID v4). Las pruebas lo
/// sustituyen por un generador con contador.
final operationKeyGeneratorProvider = Provider<String Function()>(
  (ref) =>
      () => const Uuid().v4(),
);
