/// Orden de compra en PDF tamaño carta (design de compras §15.5). El
/// contenido ([PurchaseOrderPdfContent]) es puro y tiene igualdad por valor,
/// como `TicketContent`, para que `PdfActionsBar.document` solo regenere el
/// PDF cuando cambia. Se arma solo con el [PurchaseOrderDetail] que la API
/// devolvió al usuario (AC-014).
library;

import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

/// Pie de cada página.
const String purchaseOrderPdfLegend =
    'Costos sin IVA; IVA acreditable desglosado por tasa.';

final DateFormat _date = DateFormat('dd/MM/yyyy');

/// `dd/MM/yyyy` de la fecha local de [value].
String formatPurchaseDate(DateTime value) => _date.format(value.toLocal());

/// `YYYY-MM-DD` → `dd/MM/yyyy`.
String formatDayText(String ymd) {
  final parts = ymd.split('-');
  return parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : ymd;
}

/// `BORRADOR` o `CANCELADA` según el estado; `null` en los demás.
String? purchaseOrderMark(PurchaseOrderStatus status) => switch (status) {
  PurchaseOrderStatus.draft => 'BORRADOR',
  PurchaseOrderStatus.cancelled => 'CANCELADA',
  _ => null,
};

/// `10.00 %` o `$1.00`; vacío sin descuento.
String purchaseDiscountText(DiscountInput? discount) => switch (discount) {
  null => '',
  DiscountInput(type: DiscountType.percent, :final value) =>
    '${value.toStringAsFixed(2)} %',
  DiscountInput(:final value) => formatMxn(value),
};

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Una partida de la tabla, ya con sus textos.
class PurchaseOrderPdfLine {
  const PurchaseOrderPdfLine({
    required this.line,
    required this.sku,
    required this.description,
    required this.quantity,
    required this.unitCost,
    required this.discount,
    required this.amount,
  });

  final int line;
  final String sku;
  final String description;

  /// `4 pza`.
  final String quantity;

  /// Sin IVA, 4 decimales (`$310.0000`).
  final String unitCost;

  /// `10.00 %`, `$1.00` o vacío.
  final String discount;

  /// N (`$1,240.00`).
  final String amount;

  List<String> get cells => [
    '$line',
    sku,
    description,
    quantity,
    unitCost,
    discount,
    amount,
  ];

  @override
  bool operator ==(Object other) =>
      other is PurchaseOrderPdfLine && _listEquals(other.cells, cells);

  @override
  int get hashCode => Object.hashAll(cells);
}

/// Contenido de la orden de compra en PDF, con igualdad por valor sobre
/// todos sus campos.
class PurchaseOrderPdfContent {
  const PurchaseOrderPdfContent({
    required this.filename,
    required this.headerLines,
    required this.folio,
    this.mark,
    required this.infoLines,
    required this.supplierLines,
    required this.deliveryLines,
    required this.lines,
    required this.totalLines,
    required this.total,
    this.notes,
  });

  /// `orden-compra-<FOLIO>.pdf`.
  final String filename;

  /// Nombre comercial (primero), sucursal, dirección y teléfono.
  final List<String> headerLines;
  final String folio;

  /// `BORRADOR` o `CANCELADA`.
  final String? mark;

  /// Fecha, estado y "Autorizó: …".
  final List<String> infoLines;

  /// Razón social, nombre comercial, RFC, teléfono y correo.
  final List<String> supplierLines;

  /// Almacén y sucursal; fecha esperada.
  final List<String> deliveryLines;
  final List<PurchaseOrderPdfLine> lines;

  /// Subtotal, descuento (si > 0) y una fila por tasa.
  final List<String> totalLines;

  /// `Total $1,438.40`.
  final String total;
  final String? notes;

  @override
  bool operator ==(Object other) =>
      other is PurchaseOrderPdfContent &&
      other.filename == filename &&
      _listEquals(other.headerLines, headerLines) &&
      other.folio == folio &&
      other.mark == mark &&
      _listEquals(other.infoLines, infoLines) &&
      _listEquals(other.supplierLines, supplierLines) &&
      _listEquals(other.deliveryLines, deliveryLines) &&
      _listEquals(other.lines, lines) &&
      _listEquals(other.totalLines, totalLines) &&
      other.total == total &&
      other.notes == notes;

  @override
  int get hashCode => Object.hash(
    filename,
    Object.hashAll(headerLines),
    folio,
    mark,
    Object.hashAll(infoLines),
    Object.hashAll(supplierLines),
    Object.hashAll(deliveryLines),
    Object.hashAll(lines),
    Object.hashAll(totalLines),
    total,
    notes,
  );
}

String _money(Decimal? value) => value == null ? '—' : formatMxn(value);

/// Contenido de la orden [detail] (con `inventory.read_costs`; sin costos,
/// los importes salen como `—`).
PurchaseOrderPdfContent buildPurchaseOrderContent(PurchaseOrderDetail detail) {
  final header = detail.header;
  final supplier = detail.supplier;
  final authorizedBy = detail.authorizedBy;
  final totals = detail.totals;
  final tradeName = supplier.tradeName;
  final rfc = supplier.rfc;
  final phone = supplier.phone;
  final email = supplier.email;
  final expected = detail.expectedDate;
  final notes = detail.notes?.trim();
  return PurchaseOrderPdfContent(
    filename: 'orden-compra-${detail.folio}.pdf',
    headerLines: [
      header.tradeName,
      header.branchName,
      if (header.address case final address? when address.isNotEmpty) address,
      if (header.phone case final phone? when phone.isNotEmpty) 'Tel. $phone',
    ],
    folio: detail.folio,
    mark: purchaseOrderMark(detail.status),
    infoLines: [
      'Fecha: ${formatPurchaseDate(detail.createdAt)}',
      'Estado: ${detail.status.label}',
      if (authorizedBy != null) 'Autorizó: ${authorizedBy.username}',
    ],
    supplierLines: [
      supplier.legalName,
      if (tradeName != null && tradeName != supplier.legalName) tradeName,
      if (rfc != null) 'RFC: $rfc',
      if (phone != null) 'Tel. $phone',
      ?email,
    ],
    deliveryLines: [
      'Almacén: ${detail.warehouse.label}',
      'Sucursal: ${detail.branch.name}',
      if (expected != null) 'Fecha esperada: ${formatDayText(expected)}',
    ],
    lines: [
      for (final item in detail.items)
        PurchaseOrderPdfLine(
          line: item.line,
          sku: item.sku,
          description: item.description,
          quantity: item.unit.format(item.quantity),
          unitCost: item.unitCost == null
              ? '—'
              : formatUnitCost(item.unitCost!),
          discount: purchaseDiscountText(item.discount),
          amount: _money(item.netAmount),
        ),
    ],
    totalLines: totals == null
        ? const []
        : [
            'Subtotal ${formatMxn(totals.subtotal)}',
            if (totals.discountTotal > Decimal.zero)
              'Descuento -${formatMxn(totals.discountTotal)}',
            for (final t in totals.taxDetails)
              taxDetailText(
                TaxDetail(
                  taxProfile: t.taxProfile,
                  taxRate: t.taxRate,
                  baseAmount: t.base,
                  taxAmount: t.tax,
                ),
              ),
          ],
    total: 'Total ${_money(totals?.total)}',
    notes: notes == null || notes.isEmpty ? null : notes,
  );
}

/// Carta con márgenes de 15 mm.
final PdfPageFormat purchaseOrderPageFormat = PdfPageFormat.letter.copyWith(
  marginLeft: 15 * PdfPageFormat.mm,
  marginRight: 15 * PdfPageFormat.mm,
  marginTop: 15 * PdfPageFormat.mm,
  marginBottom: 15 * PdfPageFormat.mm,
);

const List<String> _tableHeader = [
  '#',
  'SKU',
  'Descripción',
  'Cantidad',
  'Costo unitario',
  'Descuento',
  'Importe',
];

/// PDF de la orden: `pw.MultiPage` con el encabezado repetido y "Página n de
/// m". [compress] `false` deja el texto legible para las pruebas.
Future<Uint8List> buildPurchaseOrderPdf(
  PurchaseOrderPdfContent content,
  TicketFonts fonts, {
  bool compress = true,
}) {
  final regular = pw.TextStyle(font: fonts.regular, fontSize: 9);
  final bold = pw.TextStyle(font: fonts.bold, fontSize: 9);
  pw.Widget text(String value, [pw.TextStyle? style]) =>
      pw.Text(value, style: style ?? regular);
  pw.Widget block(String title, List<String> lines) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [text(title, bold), for (final l in lines) text(l)],
  );
  final mark = content.mark;
  final notes = content.notes;
  const right = {3, 4, 5, 6};

  final doc = pw.Document(compress: compress, title: content.filename);
  doc.addPage(
    pw.MultiPage(
      pageFormat: purchaseOrderPageFormat,
      header: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final (i, l) in content.headerLines.indexed)
                    i == 0 ? text(l, bold.copyWith(fontSize: 14)) : text(l),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                text('ORDEN DE COMPRA', bold.copyWith(fontSize: 12)),
                text(content.folio, bold.copyWith(fontSize: 12)),
                if (mark != null) text(mark, bold.copyWith(fontSize: 20)),
              ],
            ),
          ],
        ),
      ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          text(purchaseOrderPdfLegend),
          text('Página ${context.pageNumber} de ${context.pagesCount}'),
        ],
      ),
      build: (context) => [
        for (final l in content.infoLines) text(l),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: block('Proveedor', content.supplierLines)),
            pw.SizedBox(width: 12),
            pw.Expanded(child: block('Entregar en', content.deliveryLines)),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Table(
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(width: 0.5),
            top: pw.BorderSide(width: 0.5),
            bottom: pw.BorderSide(width: 0.5),
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(20),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(4),
            3: pw.FlexColumnWidth(1.5),
            4: pw.FlexColumnWidth(1.8),
            5: pw.FlexColumnWidth(1.3),
            6: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              repeat: true,
              children: [
                for (final (i, h) in _tableHeader.indexed)
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(3),
                    child: pw.Text(
                      h,
                      style: bold,
                      textAlign: right.contains(i)
                          ? pw.TextAlign.right
                          : pw.TextAlign.left,
                    ),
                  ),
              ],
            ),
            for (final line in content.lines)
              pw.TableRow(
                children: [
                  for (final (i, cell) in line.cells.indexed)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(3),
                      child: pw.Text(
                        cell,
                        style: regular,
                        textAlign: right.contains(i)
                            ? pw.TextAlign.right
                            : pw.TextAlign.left,
                      ),
                    ),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              for (final l in content.totalLines) text(l),
              text(content.total, bold.copyWith(fontSize: 11)),
            ],
          ),
        ),
        if (notes != null) ...[pw.SizedBox(height: 12), text('Notas: $notes')],
      ],
    ),
  );
  return doc.save();
}
