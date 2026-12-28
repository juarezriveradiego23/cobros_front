import 'package:dio/dio.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';

/// Almacenes (`/api/v1/warehouses`). Los errores salen como `ApiError`.
class WarehousesApi {
  WarehousesApi(this._dio);

  static const String path = '/api/v1/warehouses';

  final Dio _dio;

  Future<List<WarehouseInfo>> list({
    CatalogStatus status = CatalogStatus.active,
  }) => inventoryCall(() async {
    final response = await _dio.get<List<dynamic>>(
      path,
      queryParameters: {'status': status.apiValue},
    );
    return [
      for (final w in response.data!)
        WarehouseInfo.fromJson(w as Map<String, dynamic>),
    ];
  });

  Future<WarehouseInfo> create({
    required String code,
    required String name,
    required String branchId,
    bool isDefault = false,
  }) => _warehouse(
    () => _dio.post(
      path,
      data: {
        'code': code,
        'name': name,
        'branchId': branchId,
        if (isDefault) 'isDefault': true,
      },
    ),
  );

  /// La API solo acepta `isDefault: true` (se cambia marcando otro).
  Future<WarehouseInfo> update(
    String id, {
    String? name,
    bool makeDefault = false,
  }) => _warehouse(
    () => _dio.patch(
      '$path/$id',
      data: {'name': ?name, if (makeDefault) 'isDefault': true},
    ),
  );

  Future<WarehouseInfo> deactivate(String id) =>
      _warehouse(() => _dio.post('$path/$id/deactivate'));

  Future<WarehouseInfo> reactivate(String id) =>
      _warehouse(() => _dio.post('$path/$id/reactivate'));

  Future<WarehouseInfo> _warehouse(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => WarehouseInfo.fromJson((await request()).data!),
  );
}
