import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/ticket_pdf.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

import '../../helpers/fake_sales_api.dart';
import '../../helpers/pdf_text.dart';

SaleDetail _sale({String status = 'completed', Map<String, dynamic>? ticket}) =>
    SaleDetail.fromJson(saleDetailJson(status: status, ticket: ticket));

Future<String> _pdfTextOf(SaleDetail sale) async {
  final bytes = await buildTicketPdf(
    buildTicketContent(sale),
    await TicketFonts.load(),
    compress: false,
  );
  return pdfText(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el PDF trae folio, partidas, IVA por tasa, pagos, cambio y la '
      'leyenda', () async {
    final text = await _pdfTextOf(_sale());
    for (final expected in [
      'Abarrotes Demo',
      'Matriz',
      'Av. Juárez 10, Centro',
      'Tel. 55 1234 5678',
      'Folio: MATRIZ-000123',
      'Fecha: ${formatTicketDate(DateTime.parse(saleDate))}',
      'Cajero: Ana López',
      'Cliente: Público en general',
      // Partidas: cantidad con la precisión de la unidad, símbolo y nombre.
      '2 pza Refresco 600 ml',
      '\$116.00 c/u \$232.00',
      'Descuento 10.00 % -\$23.20',
      '1.250 kg Frijol Granel',
      '3 pza Galletas Paquete',
      'Subtotal \$293.88',
      'Descuento general 5.00 % -\$13.28',
      'Descuentos -\$41.48',
      'Precios con IVA incluido',
      'IVA 16 %: base \$171.00, IVA \$27.36',
      'IVA 8 %: base \$21.99, IVA \$1.76',
      'IVA 0 %: base \$30.29, IVA \$0.00',
      'TOTAL \$252.40',
      'Tarjeta •••3456 \$200.00',
      'Efectivo \$100.00',
      'Efectivo recibido \$100.00',
      'Cambio \$47.60',
      '¡Gracias por su compra!',
      'Vuelva pronto',
      'Este ticket no es un comprobante fiscal',
    ]) {
      expect(text, contains(expected), reason: expected);
    }
    expect(text, isNot(contains('CANCELADA')));
    // La referencia completa no va en el ticket.
    expect(text, isNot(contains('AUT-123456')));
  });

  test('una venta cancelada lleva la banda CANCELADA y el motivo', () async {
    final text = await _pdfTextOf(_sale(status: 'cancelled'));
    expect(text, contains('*** CANCELADA ***'));
    expect(text, contains('Motivo: El cliente devolvió el producto'));
    expect(text.indexOf('CANCELADA'), lessThan(text.indexOf('Folio:')));
    expect(text, contains('Este ticket no es un comprobante fiscal'));
  });

  test('una venta cancelada lleva un renglón por reembolso con su estado; '
      'la vigente no', () async {
    final cancelled = SaleDetail.fromJson(
      saleDetailJson(
        status: 'cancelled',
        refunds: [
          saleRefundJson(
            id: 'r-cash',
            paymentLine: 1,
            method: 'cash',
            amount: '52.40',
            status: 'completed',
          ),
          saleRefundJson(
            status: 'completed',
            completionMethod: 'transfer',
            completionReference: 'RASTREO 12345678',
          ),
          saleRefundJson(id: 'r-3', paymentLine: 3),
          saleRefundJson(
            id: 'r-4',
            paymentLine: 4,
            status: 'rejected',
            rejectionReason: 'Cambio de producto',
          ),
        ],
      ),
    );
    final text = buildTicketContent(cancelled).plainText;
    expect(text, contains(r'Reembolso efectivo  $52.40'));
    expect(text, contains(r'Reembolso transferencia  $60.00'));
    expect(text, contains('  Completado (•••5678)'));
    expect(text, contains('  Pendiente'));
    expect(text, contains('  No procede'));
    expect(text, isNot(contains('RASTREO')));
    final pdf = await _pdfTextOf(cancelled);
    expect(pdf, contains('Reembolso transferencia'));
    final open = SaleDetail.fromJson(
      saleDetailJson(refunds: [saleRefundJson()]),
    );
    expect(buildTicketContent(open).plainText, isNot(contains('Reembolso')));
  });

  test('sin dirección, teléfono ni pie solo omite esos renglones', () async {
    final text = await _pdfTextOf(
      _sale(ticket: ticketBlockJson(footer: null, address: null, phone: null)),
    );
    expect(text, isNot(contains('Tel.')));
    expect(text, isNot(contains('Gracias')));
    expect(text, contains('Este ticket no es un comprobante fiscal'));
  });

  test('rollo de 80 mm y nombre ticket-<FOLIO>.pdf', () async {
    final content = buildTicketContent(_sale());
    expect(content.filename, 'ticket-MATRIZ-000123.pdf');
    final bytes = await buildTicketPdf(content, await TicketFonts.load());
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(pdfPageWidth(bytes), closeTo(80 * PdfPageFormat.mm, 0.01));
  });

  test('TicketContent tiene igualdad por valor', () {
    expect(buildTicketContent(_sale()), buildTicketContent(_sale()));
    expect(
      buildTicketContent(_sale()).hashCode,
      buildTicketContent(_sale()).hashCode,
    );
    expect(
      buildTicketContent(_sale()),
      isNot(buildTicketContent(_sale(status: 'cancelled'))),
    );
  });

  test(
    'pdfText falla con un PDF comprimido en lugar de devolver vacío',
    () async {
      final bytes = await buildTicketPdf(
        buildTicketContent(_sale()),
        await TicketFonts.load(),
      );
      expect(() => pdfText(bytes), throwsStateError);
    },
  );

  test('maskReference deja los 4 últimos caracteres', () {
    expect(maskReference('AUT-123456'), '•••3456');
    expect(maskReference('1234'), '1234');
  });
}
