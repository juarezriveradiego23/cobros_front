import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';

import '../../helpers/fake_sales_api.dart';

void main() {
  group('whatsappUri', () {
    test('codifica acentos, \$, #, & y saltos de línea', () {
      const text = 'Café #1 & más\nTotal: \$252.40';
      final uri = whatsappUri('525512345678', text);
      expect(
        uri.toString(),
        'https://wa.me/525512345678?text='
        'Caf%C3%A9%20%231%20%26%20m%C3%A1s%0ATotal%3A%20%24252.40',
      );
      expect(uri.queryParameters['text'], text);
    });

    test('sin número el usuario elige el contacto', () {
      expect(whatsappUri(null, 'Hola').toString(), 'https://wa.me/?text=Hola');
    });
  });

  group('normalizePhone', () {
    test('vacío → sin número y sin error', () {
      expect(normalizePhone('  '), (phone: null, error: null));
    });

    test('10 dígitos → 52 + número, sin separadores', () {
      expect(normalizePhone('(55) 1234-5678'), (
        phone: '525512345678',
        error: null,
      ));
      expect(normalizePhone('55.1234.5678').phone, '525512345678');
    });

    test('11 a 15 dígitos (13 con lada) → tal cual', () {
      expect(normalizePhone('+52 1 55 1234 5678').phone, '5215512345678');
      expect(normalizePhone('+1 202 555 0123').phone, '12025550123');
    });

    test('9 dígitos, 16 dígitos o letras → error', () {
      for (final input in ['551234567', '1234567890123456', '55 1234 ABCD']) {
        expect(normalizePhone(input), (
          phone: null,
          error: whatsappPhoneError,
        ), reason: input);
      }
    });
  });

  group('whatsappTicketText', () {
    test('encabezado, partidas, total, pagos con cambio y leyenda', () {
      final sale = SaleDetail.fromJson(saleDetailJson());
      expect(
        whatsappTicketText(sale),
        [
          'Abarrotes Demo',
          'Ticket MATRIZ-000123 · ${formatTicketDate(DateTime.parse(saleDate))}',
          '2 pza Refresco 600 ml — \$198.36',
          '1.250 kg Frijol Granel — \$30.29',
          '3 pza Galletas Paquete — \$23.75',
          'Total: \$252.40',
          'Tarjeta: \$200.00 · Efectivo: \$100.00 · Cambio: \$47.60',
          'Este ticket no es un comprobante fiscal',
        ].join('\n'),
      );
    });

    test('cancelada lo indica', () {
      final sale = SaleDetail.fromJson(saleDetailJson(status: 'cancelled'));
      expect(whatsappTicketText(sale).split('\n')[1], 'CANCELADA');
    });

    test('más de 30 partidas → las primeras 30 y el resumen', () {
      final lines = [
        for (var i = 1; i <= 33; i++)
          quoteLineJson(
            line: i,
            variantId: 'v-$i',
            productName: 'Producto $i',
            onHand: null,
          ),
      ];
      final text = whatsappTicketText(
        SaleDetail.fromJson(saleDetailJson(lines: lines)),
      );
      expect(text, contains('Producto 30 —'));
      expect(text, isNot(contains('Producto 31')));
      expect(text, contains('… y 3 partidas más'));
    });
  });
}
