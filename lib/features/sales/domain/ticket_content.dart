/// Contenido del ticket de venta en renglones (design §16.8): la misma
/// fuente para el PDF y la vista previa. Puro y con igualdad por valor, para
/// saber cuándo hay que volver a generar el PDF.
library;

import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Leyenda obligatoria al pie del ticket.
const String nonFiscalLegend = 'Este ticket no es un comprobante fiscal';

/// Cliente de todas las ventas de esta fase.
const String generalPublicCustomer = 'Cliente: Público en general';

/// Nombre de la variante única de un producto (no se repite en el ticket).
const String singleVariantName = 'Única';

/// Caracteres de un renglón de 8 pt en 72 mm útiles (DejaVu Sans Mono).
const int ticketLineWidth = 40;

final DateFormat _ticketDate = DateFormat('dd/MM/yyyy HH:mm');

/// Fecha y hora del ticket en la zona del dispositivo.
String formatTicketDate(DateTime value) => _ticketDate.format(value.toLocal());

enum TicketAlign { left, center, right }

/// Un renglón: texto a la izquierda (o centrado) y, si hay, un importe a la
/// derecha ([trailing]). [size] en puntos: 8, 10 o 12.
class TicketRow {
  const TicketRow(
    this.text, {
    this.trailing,
    this.bold = false,
    this.size = 8,
    this.align = TicketAlign.left,
  });

  /// Línea divisoria.
  static const TicketRow divider = TicketRow(
    '----------------------------------------',
  );

  final String text;
  final String? trailing;
  final bool bold;
  final double size;
  final TicketAlign align;

  @override
  bool operator ==(Object other) =>
      other is TicketRow &&
      other.text == text &&
      other.trailing == trailing &&
      other.bold == bold &&
      other.size == size &&
      other.align == align;

  @override
  int get hashCode => Object.hash(text, trailing, bold, size, align);

  @override
  String toString() => trailing == null ? text : '$text  $trailing';
}

/// Renglones de un documento de rollo de 80 mm (ticket o corte) y su
/// nombre de archivo.
class TicketContent {
  const TicketContent({required this.rows, required this.filename});

  final List<TicketRow> rows;
  final String filename;

  /// Texto plano, un renglón por línea (vista previa y pruebas).
  String get plainText => rows.join('\n');

  @override
  bool operator ==(Object other) {
    if (other is! TicketContent ||
        other.filename != filename ||
        other.rows.length != rows.length) {
      return false;
    }
    for (var i = 0; i < rows.length; i++) {
      if (other.rows[i] != rows[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(filename, Object.hashAll(rows));
}

/// `ref` si tiene a lo sumo 4 caracteres; si no, `•••` y los 4 últimos.
String maskReference(String ref) =>
    ref.length <= 4 ? ref : '•••${ref.substring(ref.length - 4)}';

/// `Refresco 600 ml` o `Playera Roja / M`: sin el nombre de la variante
/// única.
String saleLineDescription(QuoteLine line) =>
    line.variantName == singleVariantName || line.variantName.isEmpty
    ? line.productName
    : '${line.productName} ${line.variantName}';

/// `2 pza Refresco 600 ml`.
String saleLineLabel(QuoteLine line) =>
    '${formatQuantity(line.quantity, line.unit.precision, symbol: line.unit.symbol)} '
    '${saleLineDescription(line)}';

String _negative(Decimal amount) => '-${formatMxn(amount)}';

String _percent(Decimal value) => '${value.toStringAsFixed(2)} %';

String _discountLabel(String label, DiscountView discount) =>
    discount.type == DiscountType.percent
    ? '$label ${_percent(discount.value)}'
    : label;

/// `IVA 16 %: base $171.00, IVA $27.36` (`Exento: base $x`).
String taxDetailText(TaxDetail detail) => detail.taxProfile == TaxProfile.exento
    ? '${detail.taxProfile.label}: base ${formatMxn(detail.baseAmount)}'
    : '${detail.taxProfile.label}: base ${formatMxn(detail.baseAmount)}, '
          'IVA ${formatMxn(detail.taxAmount)}';

String _paymentLabel(SalePayment p) {
  final reference = p.reference;
  final parts = [
    p.methodName,
    if (reference != null && reference.isNotEmpty) maskReference(reference),
    if (p.status != PaymentStatus.completed) '(${p.status.label})',
  ];
  return parts.join(' ');
}

/// Estado de un reembolso: `Pendiente`, `Completado (•••1234)` o
/// `No procede`.
String refundStatusText(SaleRefund refund) {
  final reference = refund.completionReference;
  if (refund.status == RefundStatus.completed &&
      reference != null &&
      reference.isNotEmpty) {
    return '${refund.status.label} (${maskReference(reference)})';
  }
  return refund.status.label;
}

/// Encabezado con los datos vigentes del ticket.
List<TicketRow> ticketHeaderRows(TicketInfo ticket) => [
  TicketRow(ticket.tradeName, bold: true, size: 10, align: TicketAlign.center),
  TicketRow(ticket.branchName, align: TicketAlign.center),
  if (ticket.address != null)
    TicketRow(ticket.address!, align: TicketAlign.center),
  if (ticket.phone != null)
    TicketRow('Tel. ${ticket.phone}', align: TicketAlign.center),
];

/// Ticket de [sale] (design §16.8).
TicketContent buildTicketContent(SaleDetail sale) {
  final cancellation = sale.cancellation;
  final hasCash = sale.payments.any((p) => p.method == PaymentMethod.cash);
  final rows = <TicketRow>[
    if (sale.isCancelled) ...[
      const TicketRow(
        '*** CANCELADA ***',
        bold: true,
        size: 12,
        align: TicketAlign.center,
      ),
      if (cancellation != null) TicketRow('Motivo: ${cancellation.reason}'),
      TicketRow.divider,
    ],
    ...ticketHeaderRows(sale.ticket),
    TicketRow.divider,
    TicketRow('Folio: ${sale.folio}', bold: true),
    TicketRow('Fecha: ${formatTicketDate(sale.createdAt)}'),
    TicketRow('Caja: ${sale.cashRegister.name}'),
    TicketRow('Cajero: ${sale.cashier.displayName}'),
    const TicketRow(generalPublicCustomer),
    TicketRow.divider,
    for (final line in sale.lines) ...[
      TicketRow(saleLineLabel(line)),
      TicketRow(
        '  ${formatMxn(line.unitPrice)} c/u',
        trailing: formatMxn(line.grossAmount),
      ),
      if (line.lineDiscount case final discount?)
        TicketRow(
          _discountLabel('  Descuento', discount),
          trailing: _negative(discount.amount),
        ),
    ],
    TicketRow.divider,
    TicketRow('Subtotal', trailing: formatMxn(sale.subtotal)),
    if (sale.globalDiscount case final discount?)
      TicketRow(
        _discountLabel('Descuento general', discount),
        trailing: _negative(discount.amount),
      ),
    if (sale.discountTotal > Decimal.zero)
      TicketRow('Descuentos', trailing: _negative(sale.discountTotal)),
    const TicketRow('Precios con IVA incluido'),
    for (final detail in sale.taxDetails) TicketRow(taxDetailText(detail)),
    TicketRow('TOTAL', trailing: formatMxn(sale.total), bold: true, size: 12),
    TicketRow.divider,
    for (final p in sale.payments)
      TicketRow(_paymentLabel(p), trailing: formatMxn(p.tendered)),
    if (hasCash) ...[
      TicketRow('Efectivo recibido', trailing: formatMxn(sale.cashReceived)),
      TicketRow('Cambio', trailing: formatMxn(sale.changeAmount), bold: true),
    ],
    if (sale.balanceDue > Decimal.zero)
      TicketRow('Saldo pendiente', trailing: formatMxn(sale.balanceDue)),
    if (sale.isCancelled)
      for (final refund in sale.refunds) ...[
        TicketRow(
          'Reembolso ${refund.method.label.toLowerCase()}',
          trailing: formatMxn(refund.amount),
        ),
        TicketRow('  ${refundStatusText(refund)}'),
      ],
    TicketRow.divider,
    if (sale.ticket.footer case final footer?)
      for (final line in footer.split('\n'))
        if (line.trim().isNotEmpty)
          TicketRow(line.trim(), align: TicketAlign.center),
    const TicketRow(nonFiscalLegend, align: TicketAlign.center),
  ];
  return TicketContent(rows: rows, filename: 'ticket-${sale.folio}.pdf');
}
