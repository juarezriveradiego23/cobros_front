import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Transferencias por verificar. Los errores salen como `ApiError`.
class PaymentsApi {
  PaymentsApi(this._dio);

  static const String path = '/api/v1/payments';

  final Dio _dio;

  Future<PendingTransferPage> pendingTransfers({
    String? branchId,
    String? cashRegisterId,
    String? from,
    String? to,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$path/pending-transfers',
      queryParameters: {
        'branchId': ?branchId,
        'cashRegisterId': ?cashRegisterId,
        'from': ?from,
        'to': ?to,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, PendingTransfer.fromJson);
  });

  Future<PaymentDecisionView> verify(
    String paymentId, {
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$paymentId/verify',
      options: idempotentOptions(idempotencyKey),
    );
    return PaymentDecisionView.fromJson(response.data!);
  });

  Future<PaymentDecisionView> reject(
    String paymentId, {
    required String reason,
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$paymentId/reject',
      data: {'reason': reason.trim()},
      options: idempotentOptions(idempotencyKey),
    );
    return PaymentDecisionView.fromJson(response.data!);
  });
}
