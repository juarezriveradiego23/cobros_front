import 'package:cobros_front/features/cash/data/cash_api.dart';

/// Respuestas de ejemplo de cajas, sesiones y corte. Fechas fijas en UTC.

const String cashDate = '2026-12-27T20:05:00.000Z';
const String cashCurrentPath = '${CashApi.sessionsPath}/current';

String cashSessionPath(String id) => '${CashApi.sessionsPath}/$id';
String cashReportPath(String id) => '${CashApi.sessionsPath}/$id/report';
String cashMovementsPath(String id) => '${CashApi.sessionsPath}/$id/movements';
String cashClosePath(String id) => '${CashApi.sessionsPath}/$id/close';

Map<String, dynamic> namedRefJson(String id, String code, String name) => {
  'id': id,
  'code': code,
  'name': name,
};

Map<String, dynamic> cashierJson({
  String id = 'u-cajero',
  String username = 'cajero',
  String displayName = 'Ana López',
}) => {'id': id, 'username': username, 'displayName': displayName};

Map<String, dynamic> cashRegisterJson({
  String id = 'cr-1',
  String code = 'caja-1',
  String name = 'Caja 1',
  bool isActive = true,
  Map<String, dynamic>? openSession,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'isActive': isActive,
  'deactivatedAt': isActive ? null : cashDate,
  'branch': namedRefJson('b-1', 'matriz', 'Matriz'),
  'warehouse': namedRefJson('w-1', 'principal', 'Principal'),
  'openSession': openSession,
  'createdAt': cashDate,
  'updatedAt': cashDate,
};

/// Sesión del ejemplo de RF-11: fondo 500.00, esperado 600.00 y, cerrada,
/// contado 590.00 (faltante 10.00).
Map<String, dynamic> cashSessionJson({
  String id = 's-1',
  String status = 'open',
  Map<String, dynamic>? cashier,
  String openingFloat = '500.00',
  int salesCount = 2,
  String salesTotal = '350.00',
  String expectedCash = '600.00',
  String? countedCash,
  String? difference,
  String? closeReason,
  String? closeNotes,
}) {
  final closed = status == 'closed';
  return {
    'id': id,
    'status': status,
    'cashRegister': namedRefJson('cr-1', 'caja-1', 'Caja 1'),
    'branch': namedRefJson('b-1', 'matriz', 'Matriz'),
    'warehouse': namedRefJson('w-1', 'principal', 'Principal'),
    'cashier': cashier ?? cashierJson(),
    'openedAt': '2026-12-27T15:00:00.000Z',
    'openingFloat': openingFloat,
    'salesCount': salesCount,
    'salesTotal': salesTotal,
    'expectedCash': expectedCash,
    'closedAt': closed ? cashDate : null,
    'closedBy': closed ? {'id': 'u-cajero', 'username': 'cajero'} : null,
    'closeReason': closeReason,
    'countedCash': closed ? (countedCash ?? '590.00') : null,
    'difference': closed ? (difference ?? '-10.00') : null,
    'closeNotes': closeNotes,
  };
}

Map<String, dynamic> cashMovementJson({
  String id = 'cm-1',
  String? cashSessionId = 's-1',
  String type = 'out',
  String amount = '100.00',
  String reason = 'Pago a proveedor',
}) => {
  'id': id,
  'cashSessionId': ?cashSessionId,
  'type': type,
  'amount': amount,
  'reason': reason,
  'createdAt': cashDate,
  'createdBy': {'id': 'u-cajero', 'username': 'cajero'},
};

Map<String, dynamic> _amount(int count, String amount) => {
  'count': count,
  'amount': amount,
};

/// Corte del ejemplo de RF-11 (cerrada salvo [status] `open`).
Map<String, dynamic> cashReportJson({
  String status = 'closed',
  String expectedCash = '600.00',
  String countedCash = '590.00',
  String difference = '-10.00',
}) {
  final closed = status == 'closed';
  return {
    'session': cashSessionJson(
      status: status,
      expectedCash: expectedCash,
      countedCash: countedCash,
      difference: difference,
    ),
    'preliminary': !closed,
    'ticket': {
      'tradeName': 'Abarrotes Demo',
      'footer': '¡Gracias por su compra!',
      'branchName': 'Matriz',
      'address': 'Av. Juárez 10, Centro',
      'phone': '55 1234 5678',
    },
    'sales': {
      'completedCount': 2,
      'completedTotal': '350.00',
      'cancelledCount': 1,
      'cancelledTotal': '50.00',
      'discountTotal': '12.00',
    },
    'payments': [
      {'method': 'cash', 'name': 'Efectivo', ..._amount(1, '150.00')},
      {'method': 'card', 'name': 'Tarjeta', ..._amount(1, '120.00')},
      {'method': 'transfer', 'name': 'Transferencia', ..._amount(1, '80.00')},
    ],
    'transfers': {
      'pending': _amount(1, '80.00'),
      'verified': _amount(0, '0.00'),
      'rejected': _amount(0, '0.00'),
    },
    'voided': {'cards': _amount(1, '50.00'), 'transfers': _amount(0, '0.00')},
    'taxDetails': [
      {
        'taxProfile': 'IVA_16',
        'taxRate': '0.16',
        'baseAmount': '301.72',
        'taxAmount': '48.28',
      },
    ],
    'cash': {
      'openingFloat': '500.00',
      'cashReceived': '200.00',
      'changeGiven': '50.00',
      'cashSales': '150.00',
      'cashRefunds': '0.00',
      'deposits': '50.00',
      'withdrawals': '100.00',
      'expectedCash': expectedCash,
    },
    'movements': [
      cashMovementJson(
        id: 'cm-1',
        cashSessionId: null,
        type: 'in',
        amount: '50.00',
        reason: 'Cambio',
      ),
      cashMovementJson(id: 'cm-2', cashSessionId: null),
    ],
    'countedCash': closed ? countedCash : null,
    'difference': closed ? difference : null,
  };
}
