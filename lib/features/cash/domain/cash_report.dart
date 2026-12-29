/// Corte de caja (`GET /api/v1/cash-sessions/:id/report`, design §8.4). Dart
/// puro.
library;

import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';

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

/// Contenido del corte en renglones: mismo modelo e igualdad que el ticket.
typedef CashReportContent = TicketContent;

final DateFormat _fileStamp = DateFormat('yyyyMMdd-HHmm');
final DateFormat _time = DateFormat('HH:mm');

String _count(String label, int count) => '$label ($count)';

String _minus(Decimal amount) =>
    amount == Decimal.zero ? formatMxn(amount) : '-${formatMxn(amount)}';

/// Corte de [report] (design §8.4) para el PDF y la vista previa.
CashReportContent buildCashReportContent(CashReport report) {
  final session = report.session;
  final closedAt = session.closedAt;
  final counted = report.countedCash;
  final difference = report.difference;
  final rows = <TicketRow>[
    TicketRow(
      report.preliminary ? 'CORTE PRELIMINAR' : 'CORTE DE CAJA',
      bold: true,
      size: 12,
      align: TicketAlign.center,
    ),
    ...ticketHeaderRows(report.ticket),
    TicketRow.divider,
    TicketRow('Caja: ${session.cashRegister.name}', bold: true),
    TicketRow('Cajero: ${session.cashier.displayName}'),
    TicketRow('Apertura: ${formatTicketDate(session.openedAt)}'),
    if (closedAt != null) TicketRow('Cierre: ${formatTicketDate(closedAt)}'),
    if (session.closedBy case final closedBy?)
      TicketRow('Cerró: ${closedBy.username}'),
    if (session.closeReason case final reason?) TicketRow('Motivo: $reason'),
    TicketRow.divider,
    const TicketRow('Ventas', bold: true),
    TicketRow(
      _count('Completadas', report.sales.completedCount),
      trailing: formatMxn(report.sales.completedTotal),
    ),
    TicketRow(
      _count('Canceladas', report.sales.cancelledCount),
      trailing: formatMxn(report.sales.cancelledTotal),
    ),
    TicketRow('Descuentos', trailing: formatMxn(report.sales.discountTotal)),
    TicketRow.divider,
    const TicketRow('Formas de pago', bold: true),
    for (final p in report.payments)
      TicketRow(_count(p.name, p.count), trailing: formatMxn(p.amount)),
    TicketRow(
      _count('Transferencias por verificar', report.pendingTransfers.count),
      trailing: formatMxn(report.pendingTransfers.amount),
    ),
    TicketRow(
      _count('Transferencias verificadas', report.verifiedTransfers.count),
      trailing: formatMxn(report.verifiedTransfers.amount),
    ),
    TicketRow(
      _count('Transferencias rechazadas', report.rejectedTransfers.count),
      trailing: formatMxn(report.rejectedTransfers.amount),
    ),
    TicketRow(
      _count('Tarjetas anuladas', report.voidedCards.count),
      trailing: formatMxn(report.voidedCards.amount),
    ),
    TicketRow(
      _count('Transferencias anuladas', report.voidedTransfers.count),
      trailing: formatMxn(report.voidedTransfers.amount),
    ),
    if (report.taxDetails.isNotEmpty) ...[
      const TicketRow('Precios con IVA incluido'),
      for (final detail in report.taxDetails) TicketRow(taxDetailText(detail)),
    ],
    TicketRow.divider,
    const TicketRow('Efectivo', bold: true),
    TicketRow('Fondo inicial', trailing: formatMxn(report.cash.openingFloat)),
    TicketRow(
      'Efectivo recibido',
      trailing: formatMxn(report.cash.cashReceived),
    ),
    TicketRow('Cambio entregado', trailing: _minus(report.cash.changeGiven)),
    TicketRow('Ventas en efectivo', trailing: formatMxn(report.cash.cashSales)),
    TicketRow('Devoluciones', trailing: _minus(report.cash.cashRefunds)),
    TicketRow('Entradas', trailing: formatMxn(report.cash.deposits)),
    TicketRow('Retiros', trailing: _minus(report.cash.withdrawals)),
    TicketRow(
      'Efectivo esperado',
      trailing: formatMxn(report.cash.expectedCash),
      bold: true,
      size: 10,
    ),
    if (counted != null)
      TicketRow('Efectivo contado', trailing: formatMxn(counted), bold: true),
    if (difference != null)
      TicketRow(
        'Diferencia',
        trailing: differenceLabel(difference),
        bold: true,
      ),
    if (report.movements.isNotEmpty) ...[
      TicketRow.divider,
      const TicketRow('Entradas y retiros', bold: true),
      for (final m in report.movements) ...[
        TicketRow(
          '${m.type.label} ${_time.format(m.createdAt.toLocal())}',
          trailing: m.type == CashMovementType.withdrawal
              ? _minus(m.amount)
              : formatMxn(m.amount),
        ),
        TicketRow('  ${m.reason}'),
      ],
    ],
    if (session.closeNotes case final notes?) ...[
      TicketRow.divider,
      TicketRow('Notas: $notes'),
    ],
  ];
  return CashReportContent(
    rows: rows,
    filename:
        'corte-${session.cashRegister.code}-'
        '${_fileStamp.format(session.openedAt.toLocal())}.pdf',
  );
}
