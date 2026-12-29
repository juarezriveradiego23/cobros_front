import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Confirmar, listar, ver y cancelar ventas. Los errores salen como
/// `ApiError`.
class SalesApi {
  SalesApi(this._dio);

  static const String path = '/api/v1/sales';

  final Dio _dio;

  /// `POST /sales` con [body] (el cuerpo pendiente, sin supervisor) y, si
  /// hace falta, [supervisor], que solo viaja en esta petición. Repetir con
  /// la misma [idempotencyKey] y el mismo cuerpo devuelve la misma venta.
  Future<SaleDetail> confirm(
    Map<String, dynamic> body, {
    required String idempotencyKey,
    SupervisorCredentials? supervisor,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      path,
      data: {
        ...body,
        if (supervisor != null) 'supervisor': supervisor.toJson(),
      },
      options: idempotentOptions(idempotencyKey),
    );
    return SaleDetail.fromJson(response.data!);
  });

  /// [from] y [to] salen de [dayRangeToQuery].
  Future<SalePage> list({
    String? from,
    String? to,
    String? cashRegisterId,
    String? cashSessionId,
    SaleStatus? status,
    PaymentMethod? paymentMethod,
    bool? hasRejectedPayment,
    bool? hasPendingTransfer,
    String? folio,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final folioText = folio?.trim();
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        'from': ?from,
        'to': ?to,
        'cashRegisterId': ?cashRegisterId,
        'cashSessionId': ?cashSessionId,
        'status': ?status?.apiValue,
        'paymentMethod': ?paymentMethod?.apiValue,
        'hasRejectedPayment': ?hasRejectedPayment?.toString(),
        'hasPendingTransfer': ?hasPendingTransfer?.toString(),
        if (folioText != null && folioText.isNotEmpty) 'folio': folioText,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, SaleSummary.fromJson);
  });

  Future<SaleDetail> get(String id) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>('$path/$id');
    return SaleDetail.fromJson(response.data!);
  });

  /// Cancela con [reason]; sin `sales.cancel` hace falta [supervisor].
  Future<SaleDetail> cancel(
    String id, {
    required String reason,
    required String idempotencyKey,
    SupervisorCredentials? supervisor,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$id/cancel',
      data: {
        'reason': reason.trim(),
        if (supervisor != null) 'supervisor': supervisor.toJson(),
      },
      options: idempotentOptions(idempotencyKey),
    );
    return SaleDetail.fromJson(response.data!);
  });
}
