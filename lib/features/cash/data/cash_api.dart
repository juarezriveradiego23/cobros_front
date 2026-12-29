import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/domain/cash_report.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';

/// Cajas, sesiones, movimientos de efectivo, cierre y corte. Los errores
/// salen como `ApiError`.
class CashApi {
  CashApi(this._dio);

  static const String registersPath = '/api/v1/cash-registers';
  static const String sessionsPath = '/api/v1/cash-sessions';

  final Dio _dio;

  // Cajas.

  /// Sin paginar. [includeInactive] exige `cash_registers.manage`.
  Future<List<CashRegisterView>> registers({
    String? branchId,
    bool includeInactive = false,
  }) => inventoryCall(() async {
    final response = await _dio.get<List<dynamic>>(
      registersPath,
      queryParameters: {
        'branchId': ?branchId,
        if (includeInactive) 'includeInactive': 'true',
      },
    );
    return [
      for (final r in response.data!)
        CashRegisterView.fromJson(r as Map<String, dynamic>),
    ];
  });

  Future<CashRegisterView> register(String id) =>
      _register(() => _dio.get('$registersPath/$id'));

  Future<CashRegisterView> createRegister(CashRegisterDraft draft) =>
      _register(() => _dio.post(registersPath, data: draft.toCreateJson()));

  Future<CashRegisterView> updateRegister(String id, CashRegisterDraft draft) =>
      _register(
        () => _dio.patch('$registersPath/$id', data: draft.toUpdateJson()),
      );

  Future<CashRegisterView> setRegisterActive(String id, bool active) =>
      _register(
        () => _dio.post(
          '$registersPath/$id/${active ? 'reactivate' : 'deactivate'}',
        ),
      );

  Future<CashRegisterView> _register(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => CashRegisterView.fromJson((await request()).data!),
  );

  // Sesiones.

  /// Abre una sesión en [cashRegisterId] con [openingFloat] (admite 0).
  Future<CashSessionView> open(
    String cashRegisterId,
    Decimal openingFloat, {
    required String idempotencyKey,
  }) => _session(
    () => _dio.post(
      sessionsPath,
      data: {
        'cashRegisterId': cashRegisterId,
        'openingFloat': moneyToJson(openingFloat),
      },
      options: idempotentOptions(idempotencyKey),
    ),
  );

  /// La sesión abierta del usuario; `null` si responde 404
  /// `cash_session_not_found`.
  Future<CashSessionView?> current() async {
    try {
      return await _session(() => _dio.get('$sessionsPath/current'));
    } on ApiError catch (e) {
      if (e.statusCode == 404 && e.errorCode == 'cash_session_not_found') {
        return null;
      }
      rethrow;
    }
  }

  /// [from] y [to] sobre la apertura (salen de [dayRangeToQuery]).
  Future<CashSessionPage> sessions({
    CashSessionStatus? status,
    String? cashRegisterId,
    String? cashierId,
    String? from,
    String? to,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      sessionsPath,
      queryParameters: {
        'status': ?status?.apiValue,
        'cashRegisterId': ?cashRegisterId,
        'cashierId': ?cashierId,
        'from': ?from,
        'to': ?to,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, CashSessionView.fromJson);
  });

  Future<CashSessionView> session(String id) =>
      _session(() => _dio.get('$sessionsPath/$id'));

  Future<CashReport> report(String sessionId) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$sessionsPath/$sessionId/report',
    );
    return CashReport.fromJson(response.data!);
  });

  /// Entrada o retiro (solo el cajero de la sesión).
  Future<CashMovementView> movement(
    String sessionId, {
    required CashMovementType type,
    required Decimal amount,
    required String reason,
    required String idempotencyKey,
  }) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$sessionsPath/$sessionId/movements',
      data: {
        'type': type.apiValue,
        'amount': moneyToJson(amount),
        'reason': reason.trim(),
      },
      options: idempotentOptions(idempotencyKey),
    );
    return CashMovementView.fromJson(response.data!);
  });

  /// Cierra con [countedCash] (admite 0). [notes] vacía tras `trim` se
  /// omite; [reason] es obligatorio al cerrar la sesión de otro cajero.
  Future<CashSessionView> close(
    String sessionId, {
    required Decimal countedCash,
    String? notes,
    String? reason,
    required String idempotencyKey,
  }) {
    final notesText = notes?.trim();
    final reasonText = reason?.trim();
    return _session(
      () => _dio.post(
        '$sessionsPath/$sessionId/close',
        data: {
          'countedCash': moneyToJson(countedCash),
          if (notesText != null && notesText.isNotEmpty) 'notes': notesText,
          if (reasonText != null && reasonText.isNotEmpty) 'reason': reasonText,
        },
        options: idempotentOptions(idempotencyKey),
      ),
    );
  }

  Future<CashSessionView> _session(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => inventoryCall(
    () async => CashSessionView.fromJson((await request()).data!),
  );
}
