import 'package:dio/dio.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';

/// Proveedores (`/api/v1/suppliers`). Desactivar y reactivar son
/// idempotentes y no llevan `Idempotency-Key`. Los errores salen como
/// `ApiError`.
class SuppliersApi {
  SuppliersApi(this._dio);

  static const String path = '/api/v1/suppliers';

  final Dio _dio;

  /// [status] `active` por defecto, como la API.
  Future<SupplierPage> list({
    String? search,
    CatalogStatus status = CatalogStatus.active,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final text = search?.trim();
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        if (text != null && text.isNotEmpty) 'search': text,
        'status': status.apiValue,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, SupplierSummary.fromJson);
  });

  Future<SupplierDetail> get(String id) => _detail(() => _dio.get('$path/$id'));

  Future<SupplierDetail> create(SupplierDraft draft) =>
      _detail(() => _dio.post(path, data: draft.toJson()));

  Future<SupplierDetail> update(String id, SupplierDraft draft) =>
      _detail(() => _dio.put('$path/$id', data: draft.toJson()));

  Future<SupplierDetail> deactivate(String id) =>
      _detail(() => _dio.post('$path/$id/deactivate'));

  Future<SupplierDetail> reactivate(String id) =>
      _detail(() => _dio.post('$path/$id/reactivate'));

  Future<SupplierDetail> _detail(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => SupplierDetail.fromJson((await request()).data!),
  );
}
