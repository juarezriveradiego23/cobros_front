import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/domain/purchase_whatsapp.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';

import '../../helpers/fake_purchases_api.dart';
import '../../helpers/fake_suppliers_api.dart';

PurchaseOrderDetail _order(Map<String, dynamic> json) =>
    PurchaseOrderDetail.fromJson(json);

void main() {
  final date = formatPurchaseDate(DateTime.parse(purchaseDate));

  test('texto de la orden: encabezado, partidas y totales', () {
    final text = whatsappPurchaseOrderText(
      _order(
        purchaseOrderDetailJson(
          status: 'authorized',
          notes: 'Entregar por la mañana',
          items: [
            purchaseItemJson(
              discount: {'type': 'percent', 'value': '10.00'},
              netAmount: '1116.00',
            ),
          ],
          totals: purchaseTotalsJson(
            discountTotal: '124.00',
            taxTotal: '178.56',
            total: '1294.56',
          ),
        ),
      ),
    );
    expect(
      text,
      [
        'Ferretería Demo B',
        'Orden de compra OC-MATRIZ-000001',
        'Fecha: $date',
        'Proveedor: Ferretería Mayorista del Norte, S.A. de C.V.',
        r'4 pza Pinza de electricista — $1,116.00',
        r'Subtotal: $1,240.00',
        r'Descuento: -$124.00',
        r'IVA: $178.56',
        r'Total: $1,294.56',
        'Notas: Entregar por la mañana',
      ].join('\n'),
    );
  });

  test('borrador y cancelada en el título; sin descuento no hay renglón', () {
    final draft = whatsappPurchaseOrderText(_order(purchaseOrderDetailJson()));
    expect(draft, contains('Orden de compra OC-MATRIZ-000001 · BORRADOR'));
    expect(draft, isNot(contains('Descuento')));
    expect(draft, isNot(contains('Notas')));
    final cancelled = whatsappPurchaseOrderText(
      _order(purchaseOrderDetailJson(status: 'cancelled')),
    );
    expect(cancelled, contains('OC-MATRIZ-000001 · CANCELADA'));
  });

  test('31 partidas → las primeras 30 y "… y 1 partidas más"', () {
    final text = whatsappPurchaseOrderText(
      _order(
        purchaseOrderDetailJson(
          items: [
            for (var i = 1; i <= 31; i++)
              purchaseItemJson(
                id: 'pi-$i',
                line: i,
                productName: 'Producto $i',
              ),
          ],
        ),
      ),
    );
    final lines = text.split('\n');
    expect(lines.where((l) => l.contains(' — ')), hasLength(whatsappMaxLines));
    expect(text, contains('Producto 30 —'));
    expect(text, isNot(contains('Producto 31')));
    expect(lines, contains('… y 1 partidas más'));
    expect(lines.last, r'Total: $1,438.40');
  });

  test('teléfonos sugeridos: proveedor y contactos con teléfono, en orden '
      '(R4)', () {
    final detail = _order(
      purchaseOrderDetailJson(
        supplier: purchaseSupplierJson(
          contacts: [
            supplierContactJson(),
            supplierContactJson(id: 'sc-2', name: 'Sin teléfono', phone: null),
            supplierContactJson(
              id: 'sc-3',
              name: 'Pedro Ruiz',
              phone: '81 5555 0000',
            ),
          ],
        ),
      ),
    );
    expect(purchaseOrderPhones(detail), [
      (label: 'Proveedor', phone: '8112345678'),
      (label: 'Laura Méndez', phone: '8187654321'),
      (label: 'Pedro Ruiz', phone: '81 5555 0000'),
    ]);
    final noPhone = _order(
      purchaseOrderDetailJson(
        supplier: purchaseSupplierJson(phone: null, contacts: const []),
      ),
    );
    expect(purchaseOrderPhones(noPhone), isEmpty);
  });

  test('el texto va codificado en el enlace de WhatsApp', () {
    final text = whatsappPurchaseOrderText(_order(purchaseOrderDetailJson()));
    final uri = whatsappUri('528112345678', text);
    expect(uri.host, 'wa.me');
    expect(uri.path, '/528112345678');
    expect(uri.queryParameters['text'], text);
  });
}
