/// Corte de caja en PDF de rollo de 80 mm, con el mismo patrón que el
/// ticket (design §16.8).
library;

import 'dart:typed_data';

import 'package:cobros_front/features/cash/domain/cash_report.dart';
import 'package:cobros_front/features/sales/domain/ticket_pdf.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

Future<Uint8List> buildCashReportPdf(
  CashReportContent content,
  TicketFonts fonts, {
  bool compress = true,
}) => buildRollPdf(content, fonts, compress: compress, title: content.filename);
