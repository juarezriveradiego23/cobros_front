/// Corte de caja (`GET /api/v1/cash-sessions/:id/report`, design §8.4). Dart
/// puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

Map<String, dynamic> _map(Object? value) => value as Map<String, dynamic>;

Decimal? _moneyOrNull(Object? value) =>
    value == null ? null : moneyFromJson(value);

/// Número de pagos y su importe.
class AmountCount {
  const AmountCount({required this.count, required this.amount});

  factory AmountCount.fromJson(Map<String, dynamic> json) => AmountCount(
    count: json['count'] as int,
    amount: moneyFromJson(json['amount']),
  );

  final int count;
  final Decimal amount;
}

/// Fila de `payments[]`: una por forma de pago (también las que no tuvieron
/// pagos), sin los rechazados.
class ReportPaymentRow {
  const ReportPaymentRow({
    required this.method,
    required this.name,
    required this.count,
    required this.amount,
  });

  factory ReportPaymentRow.fromJson(Map<String, dynamic> json) =>
      ReportPaymentRow(
        method: json['method'] as String,
        name: json['name'] as String,
        count: json['count'] as int,
        amount: moneyFromJson(json['amount']),
      );

  final String method;
  final String name;
  final int count;
  final Decimal amount;
}

class ReportSales {
  const ReportSales({
    required this.completedCount,
    required this.completedTotal,
    required this.cancelledCount,
    required this.cancelledTotal,
    required this.discountTotal,
  });

  factory ReportSales.fromJson(Map<String, dynamic> json) => ReportSales(
    completedCount: json['completedCount'] as int,
    completedTotal: moneyFromJson(json['completedTotal']),
    cancelledCount: json['cancelledCount'] as int,
    cancelledTotal: moneyFromJson(json['cancelledTotal']),
    discountTotal: moneyFromJson(json['discountTotal']),
  );

  final int completedCount;
  final Decimal completedTotal;
  final int cancelledCount;
  final Decimal cancelledTotal;

  /// De las ventas completadas.
  final Decimal discountTotal;
}

/// Cifras del efectivo; [expectedCash] = fondo + ventas − devoluciones +
/// entradas − retiros.
class ReportCash {
  const ReportCash({
    required this.openingFloat,
    required this.cashReceived,
    required this.changeGiven,
    required this.cashSales,
    required this.cashRefunds,
    required this.deposits,
    required this.withdrawals,
    required this.expectedCash,
  });

  factory ReportCash.fromJson(Map<String, dynamic> json) => ReportCash(
    openingFloat: moneyFromJson(json['openingFloat']),
    cashReceived: moneyFromJson(json['cashReceived']),
    changeGiven: moneyFromJson(json['changeGiven']),
    cashSales: moneyFromJson(json['cashSales']),
    cashRefunds: moneyFromJson(json['cashRefunds']),
    deposits: moneyFromJson(json['deposits']),
    withdrawals: moneyFromJson(json['withdrawals']),
    expectedCash: moneyFromJson(json['expectedCash']),
  );

  final Decimal openingFloat;
  final Decimal cashReceived;
  final Decimal changeGiven;
  final Decimal cashSales;
  final Decimal cashRefunds;
  final Decimal deposits;
  final Decimal withdrawals;
  final Decimal expectedCash;
}

class CashReport {
  const CashReport({
    required this.session,
    required this.preliminary,
    required this.ticket,
    required this.sales,
    required this.payments,
    required this.pendingTransfers,
    required this.verifiedTransfers,
    required this.rejectedTransfers,
    required this.voidedCards,
    required this.voidedTransfers,
    required this.taxDetails,
    required this.cash,
    required this.movements,
    this.countedCash,
    this.difference,
  });

  factory CashReport.fromJson(Map<String, dynamic> json) {
    final transfers = _map(json['transfers']);
    final voided = _map(json['voided']);
    return CashReport(
      session: CashSessionView.fromJson(_map(json['session'])),
      preliminary: json['preliminary'] as bool,
      ticket: TicketInfo.fromJson(_map(json['ticket'])),
      sales: ReportSales.fromJson(_map(json['sales'])),
      payments: [
        for (final p in json['payments'] as List<dynamic>)
          ReportPaymentRow.fromJson(_map(p)),
      ],
      pendingTransfers: AmountCount.fromJson(_map(transfers['pending'])),
      verifiedTransfers: AmountCount.fromJson(_map(transfers['verified'])),
      rejectedTransfers: AmountCount.fromJson(_map(transfers['rejected'])),
      voidedCards: AmountCount.fromJson(_map(voided['cards'])),
      voidedTransfers: AmountCount.fromJson(_map(voided['transfers'])),
      taxDetails: [
        for (final t in json['taxDetails'] as List<dynamic>)
          TaxDetail.fromJson(_map(t)),
      ],
      cash: ReportCash.fromJson(_map(json['cash'])),
      movements: [
        for (final m in json['movements'] as List<dynamic>)
          CashMovementView.fromJson(_map(m)),
      ],
      countedCash: _moneyOrNull(json['countedCash']),
      difference: _moneyOrNull(json['difference']),
    );
  }

  final CashSessionView session;

  /// La sesión sigue abierta: sin contado ni diferencia.
  final bool preliminary;
  final TicketInfo ticket;
  final ReportSales sales;
  final List<ReportPaymentRow> payments;
  final AmountCount pendingTransfers;
  final AmountCount verifiedTransfers;
  final AmountCount rejectedTransfers;
  final AmountCount voidedCards;
  final AmountCount voidedTransfers;
  final List<TaxDetail> taxDetails;
  final ReportCash cash;
  final List<CashMovementView> movements;
  final Decimal? countedCash;
  final Decimal? difference;
}
