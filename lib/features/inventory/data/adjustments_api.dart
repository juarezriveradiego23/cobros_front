import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/operation_result.dart';

/// Ajustes de inventario. Los errores salen como `ApiError`.
class AdjustmentsApi {
  AdjustmentsApi(this._dio);

  static const String path = '/api/v1/inventory/adjustments';

  final Dio _dio;

  Future<AdjustmentPage> list({
    String? warehouseId,
    AdjustmentStatus? status,
    AdjustmentReason? reason,
    String? from,
    String? to,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        'warehouseId': ?warehouseId,
        'status': ?status?.apiValue,
        'reason': ?reason?.apiValue,
        'from': ?from,
        'to': ?to,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, AdjustmentSummary.fromJson);
  });

  Future<AdjustmentDetail> get(String id) =>
      _detail(() => _dio.get('$path/$id'));

  Future<AdjustmentDetail> create(AdjustmentDraft draft) =>
      _detail(() => _dio.post(path, data: draft.toJson()));

  Future<AdjustmentDetail> update(String id, AdjustmentDraft draft) =>
      _detail(() => _dio.put('$path/$id', data: draft.toJson()));

  Future<AdjustmentDetail> cancel(String id) =>
      _detail(() => _dio.post('$path/$id/cancel'));

  /// Mueve existencias; repetir con la misma [idempotencyKey] devuelve el
  /// mismo resultado.
  Future<OperationResult<AdjustmentDetail>> apply(
    String id, {
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$id/apply',
      options: idempotentOptions(idempotencyKey),
    );
    return OperationResult.fromJson(response.data!, AdjustmentDetail.fromJson);
  });

  Future<AdjustmentDetail> _detail(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => AdjustmentDetail.fromJson((await request()).data!),
  );
}
