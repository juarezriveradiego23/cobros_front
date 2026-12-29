/// Ticket en PDF de rollo de 80 mm (design §16.8). Se genera en la app con
/// `package:pdf` (Dart puro): funciona sin red y en todas las plataformas.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

/// 80 mm de ancho, alto continuo y 72 mm útiles.
final PdfPageFormat ticketPageFormat = PdfPageFormat.roll80.copyWith(
  marginLeft: 4 * PdfPageFormat.mm,
  marginRight: 4 * PdfPageFormat.mm,
  marginTop: 4 * PdfPageFormat.mm,
  marginBottom: 6 * PdfPageFormat.mm,
);

pw.TextAlign _textAlign(TicketAlign align) => switch (align) {
  TicketAlign.left => pw.TextAlign.left,
  TicketAlign.center => pw.TextAlign.center,
  TicketAlign.right => pw.TextAlign.right,
};

pw.Widget _row(TicketRow row, TicketFonts fonts) {
  final style = pw.TextStyle(
    font: row.bold ? fonts.bold : fonts.regular,
    fontSize: row.size,
  );
  final trailing = row.trailing;
  if (trailing == null) {
    return pw.SizedBox(
      width: double.infinity,
      child: pw.Text(row.text, style: style, textAlign: _textAlign(row.align)),
    );
  }
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: pw.Text(row.text, style: style)),
      pw.SizedBox(width: 4),
      pw.Text(trailing, style: style, textAlign: pw.TextAlign.right),
    ],
  );
}

/// PDF de un [TicketContent] (ticket o corte) en un rollo de 80 mm.
/// [compress] `false` deja el texto legible para las pruebas.
Future<Uint8List> buildRollPdf(
  TicketContent content,
  TicketFonts fonts, {
  bool compress = true,
  String? title,
}) {
  final doc = pw.Document(compress: compress, title: title);
  doc.addPage(
    pw.Page(
      pageFormat: ticketPageFormat,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [for (final row in content.rows) _row(row, fonts)],
      ),
    ),
  );
  return doc.save();
}

/// Ticket de venta en PDF (`ticket-<FOLIO>.pdf`).
Future<Uint8List> buildTicketPdf(
  TicketContent content,
  TicketFonts fonts, {
  bool compress = true,
}) => buildRollPdf(content, fonts, compress: compress, title: content.filename);
