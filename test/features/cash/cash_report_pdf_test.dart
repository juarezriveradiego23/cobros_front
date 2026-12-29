import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:cobros_front/features/cash/domain/cash_report.dart';
import 'package:cobros_front/features/cash/domain/cash_report_pdf.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

import '../../helpers/fake_cash_api.dart';
import '../../helpers/pdf_text.dart';

Future<String> _textOf(CashReport report) async => pdfText(
  await buildCashReportPdf(
    buildCashReportContent(report),
    await TicketFonts.load(),
    compress: false,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'corte cerrado: esperado, contado, diferencia y formas de pago',
    () async {
      final text = await _textOf(CashReport.fromJson(cashReportJson()));
      for (final expected in [
        'CORTE DE CAJA',
        'Abarrotes Demo',
        'Caja: Caja 1',
        'Cajero: Ana López',
        'Completadas (2) \$350.00',
        'Canceladas (1) \$50.00',
        'Efectivo (1) \$150.00',
        'Tarjeta (1) \$120.00',
        'Transferencia (1) \$80.00',
        'Transferencias por verificar (1) \$80.00',
        'Tarjetas anuladas (1) \$50.00',
        'IVA 16 %: base \$301.72, IVA \$48.28',
        'Fondo inicial \$500.00',
        'Ventas en efectivo \$150.00',
        'Entradas \$50.00',
        'Retiros -\$100.00',
        'Efectivo esperado \$600.00',
        'Efectivo contado \$590.00',
        'Diferencia Faltante \$10.00',
        'Pago a proveedor',
      ]) {
        expect(text, contains(expected), reason: expected);
      }
      expect(text, matches(RegExp(r'Retiro \d\d:\d\d -\$100\.00')));
      expect(text, matches(RegExp(r'Entrada \d\d:\d\d \$50\.00')));
      expect(text, isNot(contains('PRELIMINAR')));
    },
  );

  test('corte preliminar: sin contado ni diferencia', () async {
    final text = await _textOf(
      CashReport.fromJson(
        cashReportJson(status: 'open', expectedCash: '650.00'),
      ),
    );
    expect(text, contains('CORTE PRELIMINAR'));
    expect(text, contains('Efectivo esperado \$650.00'));
    expect(text, isNot(contains('Efectivo contado')));
    expect(text, isNot(contains('Diferencia')));
  });

  test('rollo de 80 mm, nombre por caja y fecha, igualdad por valor', () async {
    final report = CashReport.fromJson(cashReportJson());
    final content = buildCashReportContent(report);
    expect(
      content.filename,
      matches(RegExp(r'^corte-caja-1-\d{8}-\d{4}\.pdf$')),
    );
    expect(
      content,
      buildCashReportContent(CashReport.fromJson(cashReportJson())),
    );
    expect(
      content,
      isNot(
        buildCashReportContent(
          CashReport.fromJson(cashReportJson(expectedCash: '700.00')),
        ),
      ),
    );
    final bytes = await buildCashReportPdf(content, await TicketFonts.load());
    expect(pdfPageWidth(bytes), closeTo(80 * PdfPageFormat.mm, 0.01));
  });
}
