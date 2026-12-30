import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/cash/data/cash_api.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/pos/data/pos_api.dart';
import 'package:cobros_front/features/pos/presentation/pos_providers.dart';
import 'package:cobros_front/features/sales/data/payments_api.dart';
import 'package:cobros_front/features/sales/data/refunds_api.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';
import 'package:cobros_front/features/sales/data/ticket_settings_api.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

import 'fake_cash_api.dart';
import 'fake_pos_api.dart';
import 'routing_http_adapter.dart';

export 'fake_cash_api.dart';
export 'fake_pos_api.dart';

/// Respuestas de ejemplo de ventas, pagos y datos del ticket. La venta de
/// ejemplo es el caso A (total 252.40) cobrado con tarjeta 200.00 + efectivo
/// 100.00 (cambio 47.60, design §9.1).

const String saleDate = '2026-12-27T20:05:00.000Z';

String salePath(String id) => '${SalesApi.path}/$id';
String saleCancelPath(String id) => '${SalesApi.path}/$id/cancel';
String refundCompletePath(String id) => '${RefundsApi.path}/$id/complete';
String refundRejectPath(String id) => '${RefundsApi.path}/$id/reject';

/// Reembolso del detalle de la venta (`refunds[]`).
Map<String, dynamic> saleRefundJson({
  String id = 'r-1',
  String paymentId = 'p-3',
  int paymentLine = 2,
  String method = 'transfer',
  String amount = '60.00',
  String status = 'pending',
  String? completionMethod,
  String? completionReference,
  String? rejectionReason,
}) => {
  'id': id,
  'paymentId': paymentId,
  'paymentLine': paymentLine,
  'method': method,
  'amount': amount,
  'status': status,
  'completionMethod': completionMethod,
  'completionReference': completionReference,
  'completedAt': status == 'completed' ? saleDate : null,
  'rejectedAt': status == 'rejected' ? saleDate : null,
  'rejectionReason': rejectionReason,
};

/// Renglón de `GET /refunds` y respuesta de completar o rechazar.
Map<String, dynamic> refundRowJson({
  String id = 'r-1',
  String saleId = 'sale-2',
  String folio = 'MATRIZ-000124',
  String status = 'pending',
  String method = 'transfer',
  String amount = '60.00',
  String? completionMethod,
  String? completionReference,
  String? rejectionReason,
  String? paymentReference = 'SPEI 0042',
}) => {
  ...saleRefundJson(
    id: id,
    method: method,
    amount: amount,
    status: status,
    completionMethod: completionMethod,
    completionReference: completionReference,
    rejectionReason: rejectionReason,
  ),
  'saleId': saleId,
  'folio': folio,
  'reason': 'El cliente devolvió el producto',
  'createdAt': saleDate,
  'createdBy': {'id': 'u-gerente', 'username': 'gerente'},
  'branch': {'id': 'b-1', 'name': 'Matriz'},
  'cashRegister': {'id': 'cr-1', 'name': 'Caja 1'},
  'paymentReference': paymentReference,
  'completionNotes': null,
  'completedBy': null,
  'rejectedBy': null,
};

Map<String, dynamic> salePaymentJson({
  String id = 'p-1',
  int line = 1,
  String method = 'card',
  String? methodName,
  String amount = '200.00',
  String? tendered,
  String changeAmount = '0.00',
  String? reference = 'AUT-123456',
  String status = 'completed',
}) => {
  'id': id,
  'line': line,
  'method': method,
  'methodName':
      methodName ??
      const {
        'cash': 'Efectivo',
        'card': 'Tarjeta',
        'transfer': 'Transferencia',
      }[method],
  'amount': amount,
  'tendered': tendered ?? amount,
  'changeAmount': changeAmount,
  'reference': method == 'cash' ? null : reference,
  'status': status,
  'statusChangedAt': saleDate,
};

List<Map<String, dynamic>> caseAPaymentsJson() => [
  salePaymentJson(),
  salePaymentJson(
    id: 'p-2',
    line: 2,
    method: 'cash',
    amount: '52.40',
    tendered: '100.00',
    changeAmount: '47.60',
  ),
];

Map<String, dynamic> ticketBlockJson({
  String tradeName = 'Abarrotes Demo',
  String? footer = '¡Gracias por su compra!\nVuelva pronto',
  String branchName = 'Matriz',
  String? address = 'Av. Juárez 10, Centro',
  String? phone = '55 1234 5678',
}) => {
  'tradeName': tradeName,
  'footer': footer,
  'branchName': branchName,
  'address': address,
  'phone': phone,
};

Map<String, dynamic> saleDetailJson({
  String id = 'sale-1',
  String folio = 'MATRIZ-000123',
  String status = 'completed',
  bool sessionOpen = true,
  List<Map<String, dynamic>>? lines,
  List<Map<String, dynamic>>? payments,
  String total = '252.40',
  String cashReceived = '100.00',
  String changeAmount = '47.60',
  String? cancelReason = 'El cliente devolvió el producto',
  Map<String, dynamic>? ticket,
  List<Map<String, dynamic>> refunds = const [],
}) {
  final cancelled = status == 'cancelled';
  return {
    'id': id,
    'folio': folio,
    'status': status,
    'origin': 'pos',
    'createdAt': saleDate,
    'clientCreatedAt': saleDate,
    'deviceId': '6f1c2a5e-6a7b-4c1d-9e2f-0a1b2c3d4e5f',
    'branch': namedRefJson('b-1', 'matriz', 'Matriz'),
    'cashRegister': namedRefJson('cr-1', 'caja-1', 'Caja 1'),
    'cashSession': {'id': 's-1', 'isOpen': sessionOpen},
    'warehouse': namedRefJson('w-1', 'principal', 'Principal'),
    'cashier': cashierJson(),
    'customer': null,
    'lines': lines ?? caseALinesJson(onHand: null),
    'globalDiscount': {'type': 'percent', 'value': '5.00', 'amount': '13.28'},
    'subtotal': '293.88',
    'discountTotal': '41.48',
    'taxTotal': '29.12',
    'total': total,
    'cashReceived': cashReceived,
    'changeAmount': changeAmount,
    'taxDetails': caseATaxDetailsJson(),
    'payments': payments ?? caseAPaymentsJson(),
    'refunds': refunds,
    'balanceDue': '0.00',
    'flags': {
      'hasRejectedPayment': false,
      'hasPendingTransfer': false,
      'hasPendingRefund': refunds.any((r) => r['status'] == 'pending'),
    },
    'discountAuthorization': {
      'authorizedBy': {'id': 'u-gerente', 'username': 'gerente'},
      'maxDiscountPercent': '20.83',
      'limitPercent': '10.00',
    },
    'cancellation': cancelled
        ? {
            'cancelledAt': saleDate,
            'cancelledBy': {'id': 'u-gerente', 'username': 'gerente'},
            'authorizedBy': {'id': 'u-gerente', 'username': 'gerente'},
            'reason': cancelReason,
          }
        : null,
    'ticket': ticket ?? ticketBlockJson(),
  };
}

Map<String, dynamic> saleSummaryJson({
  String id = 'sale-1',
  String folio = 'MATRIZ-000123',
  String status = 'completed',
  String total = '252.40',
  List<String> paymentMethods = const ['card', 'cash'],
}) => {
  'id': id,
  'folio': folio,
  'createdAt': saleDate,
  'cashRegister': {'id': 'cr-1', 'name': 'Caja 1'},
  'cashier': {'id': 'u-cajero', 'username': 'cajero'},
  'total': total,
  'status': status,
  'paymentMethods': paymentMethods,
  'flags': {'hasRejectedPayment': false, 'hasPendingTransfer': false},
};

Map<String, dynamic> pendingTransferJson({
  String id = 'p-3',
  String saleId = 'sale-2',
  String folio = 'MATRIZ-000124',
  String amount = '152.40',
  String reference = 'SPEI 0042',
}) => {
  'id': id,
  'saleId': saleId,
  'folio': folio,
  'createdAt': saleDate,
  'branch': {'id': 'b-1', 'name': 'Matriz'},
  'cashRegister': {'id': 'cr-1', 'name': 'Caja 1'},
  'cashier': {'id': 'u-cajero', 'username': 'cajero'},
  'amount': amount,
  'reference': reference,
};

/// Respuesta de verificar o rechazar.
Map<String, dynamic> paymentDecisionJson({
  String id = 'p-3',
  String status = 'verified',
}) => {
  ...salePaymentJson(
    id: id,
    method: 'transfer',
    amount: '152.40',
    reference: 'SPEI 0042',
    status: status,
  ),
  'saleId': 'sale-2',
  'folio': 'MATRIZ-000124',
};

Map<String, dynamic> ticketSettingsJson({
  String? tradeName = 'Abarrotes Demo',
  String effectiveTradeName = 'Abarrotes Demo',
  String? footer = '¡Gracias por su compra!',
}) => {
  'tradeName': tradeName,
  'effectiveTradeName': effectiveTradeName,
  'footer': footer,
  'branches': [
    {
      'id': 'b-1',
      'code': 'matriz',
      'name': 'Matriz',
      'address': 'Av. Juárez 10, Centro',
      'phone': '55 1234 5678',
    },
  ],
};

/// APIs reales de POS, ventas, pagos, datos del ticket y caja sobre un
/// [RoutingHttpAdapter], con claves de idempotencia `key-1`, `key-2`, … Por
/// defecto responde los ajustes del POS, las formas de pago y una sesión
/// abierta (`GET /cash-sessions/current`); cada prueba agrega o reemplaza
/// rutas con `adapter.on`.
class FakeSalesBackend {
  FakeSalesBackend() {
    dio.httpClientAdapter = adapter;
    adapter
      ..on('GET', posSettingsPath, (_) => FakeResponse(200, posSettingsJson()))
      ..on(
        'GET',
        PosApi.paymentMethodsPath,
        (_) => FakeResponse(200, paymentMethodsJson()),
      )
      ..on('GET', cashCurrentPath, (_) => FakeResponse(200, cashSessionJson()));
  }

  final RoutingHttpAdapter adapter = RoutingHttpAdapter();
  final Dio dio = createDio('http://api.test');

  /// Claves entregadas por el generador, en orden.
  final List<String> keys = [];

  String nextKey() {
    final key = 'key-${keys.length + 1}';
    keys.add(key);
    return key;
  }

  /// Sin sesión abierta: `GET /cash-sessions/current` → 404.
  void withoutSession() => adapter.on(
    'GET',
    cashCurrentPath,
    (_) => const FakeResponse(404, {
      'statusCode': 404,
      'error': 'Not Found',
      'message': 'La sesión de caja no existe',
      'errorCode': 'cash_session_not_found',
    }),
  );

  List<Override> get overrides => [
    posApiProvider.overrideWithValue(PosApi(dio)),
    salesApiProvider.overrideWithValue(SalesApi(dio)),
    paymentsApiProvider.overrideWithValue(PaymentsApi(dio)),
    refundsApiProvider.overrideWithValue(RefundsApi(dio)),
    ticketSettingsApiProvider.overrideWithValue(TicketSettingsApi(dio)),
    cashApiProvider.overrideWithValue(CashApi(dio)),
    operationKeyGeneratorProvider.overrideWithValue(nextKey),
  ];
}
