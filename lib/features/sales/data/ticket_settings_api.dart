import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Datos del ticket (nombre comercial, pie y datos por sucursal). Los `PUT`
/// son parciales: un campo ausente no cambia; `null` o vacío lo borra.
class TicketSettingsApi {
  TicketSettingsApi(this._dio);

  static const String path = '/api/v1/ticket-settings';

  final Dio _dio;

  Future<TicketSettings> get() => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(path);
    return TicketSettings.fromJson(response.data!);
  });

  /// [fields] con las claves `tradeName` y `footer` que cambian.
  Future<TicketSettings> update(Map<String, String?> fields) => inventoryCall(
    () async {
      final response = await _dio.put<Map<String, dynamic>>(path, data: fields);
      return TicketSettings.fromJson(response.data!);
    },
  );

  /// [fields] con las claves `address` y `phone` que cambian.
  Future<TicketSettings> updateBranch(
    String branchId,
    Map<String, String?> fields,
  ) => inventoryCall(() async {
    final response = await _dio.put<Map<String, dynamic>>(
      '$path/branches/$branchId',
      data: fields,
    );
    return TicketSettings.fromJson(response.data!);
  });
}
