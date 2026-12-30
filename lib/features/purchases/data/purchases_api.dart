import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';

/// Órdenes de compra y recepciones (`/api/v1/purchase-orders`, design de
/// compras §5). Autorizar, cerrar, cancelar, recibir y la recepción directa
/// llevan `Idempotency-Key`; el resto no. Sin `inventory.read_costs` la API
/// omite los costos y los modelos los dejan en `null`. Los errores salen como
/// `ApiError`.
class PurchasesApi {
  PurchasesApi(this._dio);

  static const String path = '/api/v1/purchase-orders';
  static const String directPath = '$path/direct';

  final Dio _dio;

  Future<PurchaseOrderPage> list(
    PurchaseOrderFilter filter, {
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        ...filter.toQuery(),
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(
      response.data!,
      PurchaseOrderSummary.fromJson,
    );
  });

  Future<PurchaseOrderDetail> get(String id) =>
      _detail(() => _dio.get('$path/$id'));

  /// Nuevo borrador.
  Future<PurchaseOrderDetail> create(PurchaseDraft draft) =>
      _detail(() => _dio.post(path, data: draft.toJson()));

  /// Reemplaza el borrador completo.
  Future<PurchaseOrderDetail> update(String id, PurchaseDraft draft) =>
      _detail(() => _dio.put('$path/$id', data: draft.toJson()));

  /// [version] es la que el usuario revisó (409 `purchase_order_changed`
  /// si cambió).
  Future<PurchaseOrderDetail> authorize(
    String id,
    int version, {
    required String idempotencyKey,
  }) => _detail(
    () => _dio.post(
      '$path/$id/authorize',
      data: {'version': version},
      options: idempotentOptions(idempotencyKey),
    ),
  );

  Future<PurchaseOrderDetail> close(
    String id,
    String reason, {
    required String idempotencyKey,
  }) => _detail(
    () => _dio.post(
      '$path/$id/close',
      data: {'reason': reason.trim()},
      options: idempotentOptions(idempotencyKey),
    ),
  );

  Future<PurchaseOrderDetail> cancel(
    String id,
    String reason, {
    required String idempotencyKey,
  }) => _detail(
    () => _dio.post(
      '$path/$id/cancel',
      data: {'reason': reason.trim()},
      options: idempotentOptions(idempotencyKey),
    ),
  );

  Future<ReceiptOperationResult> receive(
    String id,
    ReceiptDraft draft, {
    required String idempotencyKey,
  }) => _receipt(
    () => _dio.post(
      '$path/$id/receipts',
      data: draft.toJson(),
      options: idempotentOptions(idempotencyKey),
    ),
  );

  /// Orden y recepción completa en un paso (201 también en la repetición).
  Future<ReceiptOperationResult> receiveDirect(
    DirectReceiptDraft draft, {
    required String idempotencyKey,
  }) => _receipt(
    () => _dio.post(
      directPath,
      data: draft.toJson(),
      options: idempotentOptions(idempotencyKey),
    ),
  );

  Future<PurchaseOrderDetail> _detail(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => PurchaseOrderDetail.fromJson((await request()).data!),
  );

  Future<ReceiptOperationResult> _receipt(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => ReceiptOperationResult.fromJson((await request()).data!),
  );
}
