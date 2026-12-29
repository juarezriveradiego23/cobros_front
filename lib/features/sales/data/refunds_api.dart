import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Reembolsos de ventas canceladas: listar, completar y rechazar. Los
/// errores salen como `ApiError`.
class RefundsApi {
  RefundsApi(this._dio);

  static const String path = '/api/v1/refunds';

  final Dio _dio;

  Future<RefundPage> list({
    RefundStatus status = RefundStatus.pending,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: {
        'status': status.apiValue,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, RefundRow.fromJson);
  });

  /// Completa con la forma de la devolución; [reference] es obligatoria con
  /// transferencia (la valida el diálogo y la API).
  Future<RefundRow> complete(
    String refundId, {
    required RefundMethod method,
    String? reference,
    String? notes,
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final trimmedReference = reference?.trim();
    final trimmedNotes = notes?.trim();
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$refundId/complete',
      data: {
        'method': method.apiValue,
        if (trimmedReference != null && trimmedReference.isNotEmpty)
          'reference': trimmedReference,
        if (trimmedNotes != null && trimmedNotes.isNotEmpty)
          'notes': trimmedNotes,
      },
      options: idempotentOptions(idempotencyKey),
    );
    return RefundRow.fromJson(response.data!);
  });

  /// "No procede", con motivo.
  Future<RefundRow> reject(
    String refundId, {
    required String reason,
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/$refundId/reject',
      data: {'reason': reason.trim()},
      options: idempotentOptions(idempotencyKey),
    );
    return RefundRow.fromJson(response.data!);
  });
}
