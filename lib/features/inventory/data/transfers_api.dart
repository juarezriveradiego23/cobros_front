import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/operation_result.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';

/// Transferencias entre almacenes. Los errores salen como `ApiError`.
class TransfersApi {
  TransfersApi(this._dio);

  static const String path = '/api/v1/inventory/transfers';

  final Dio _dio;

  Future<TransferPage> list({
    String? sourceWarehouseId,
    String? destinationWarehouseId,
    String? warehouseId,
    TransferStatus? status,
    String? from,
    String? to,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        'sourceWarehouseId': ?sourceWarehouseId,
        'destinationWarehouseId': ?destinationWarehouseId,
        'warehouseId': ?warehouseId,
        'status': ?status?.apiValue,
        'from': ?from,
        'to': ?to,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, TransferSummary.fromJson);
  });

  Future<TransferDetail> get(String id) => _detail(() => _dio.get('$path/$id'));

  Future<TransferDetail> create(TransferDraft draft) =>
      _detail(() => _dio.post(path, data: draft.toJson()));

  Future<TransferDetail> update(String id, TransferDraft draft) =>
      _detail(() => _dio.put('$path/$id', data: draft.toJson()));

  Future<TransferDetail> cancel(String id) =>
      _detail(() => _dio.post('$path/$id/cancel'));

  Future<OperationResult<TransferDetail>> send(
    String id, {
    required String idempotencyKey,
  }) => _operation(
    () =>
        _dio.post('$path/$id/send', options: idempotentOptions(idempotencyKey)),
  );

  Future<OperationResult<TransferDetail>> receive(
    String id,
    List<ReceiveLine> items, {
    required String idempotencyKey,
  }) => _operation(
    () => _dio.post(
      '$path/$id/receive',
      data: {
        'items': [for (final i in items) i.toJson()],
      },
      options: idempotentOptions(idempotencyKey),
    ),
  );

  Future<OperationResult<TransferDetail>> _operation(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => OperationResult.fromJson(
      (await request()).data!,
      TransferDetail.fromJson,
    ),
  );

  Future<TransferDetail> _detail(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => TransferDetail.fromJson((await request()).data!),
  );
}
