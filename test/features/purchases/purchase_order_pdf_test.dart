import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

import '../../helpers/fake_purchases_api.dart';
import '../../helpers/pdf_text.dart';

/// Orden con dos tasas, descuento en % y en monto, notas y fecha esperada.
PurchaseOrderDetail _order({String status = 'authorized'}) =>
    PurchaseOrderDetail.fromJson(
      purchaseOrderDetailJson(
        status: status,
        notes: 'Entregar por la mañana',
        expectedDate: '2027-01-15',
        items: [
          purchaseItemJson(
            discount: {'type': 'percent', 'value': '10.00'},
            discountAmount: '124.00',
            netAmount: '1116.00',
            taxAmount: '178.56',
            totalAmount: '1294.56',
          ),
          purchaseItemJson(
            id: 'pi-2',
            line: 2,
            variantId: 'v-kg',
            sku: 'DEMOB-CLA-KG',
            productName: 'Clavo',
            variantName: '2 pulgadas',
            symbol: 'kg',
            precision: 3,
            quantity: '1.250',
            taxProfile: 'IVA_0',
            taxRate: '0.00',
            unitCost: '92.3333',
            discount: {'type': 'amount', 'value': '1.00'},
            grossAmount: '115.42',
            discountAmount: '1.00',
            netAmount: '114.42',
            taxAmount: '0.00',
            totalAmount: '114.42',
          ),
        ],
        totals: purchaseTotalsJson(
          subtotal: '1355.42',
          discountTotal: '125.00',
          taxTotal: '178.56',
          total: '1408.98',
          taxDetails: [
            {
              'taxProfile': 'IVA_16',
              'taxRate': '0.16',
              'base': '1116.00',
              'tax': '178.56',
            },
            {
              'taxProfile': 'IVA_0',
              'taxRate': '0.00',
              'base': '114.42',
              'tax': '0.00',
            },
          ],
        ),
      ),
    );

Future<String> _pdfTextOf(PurchaseOrderDetail detail) async => pdfText(
  await buildPurchaseOrderPdf(
    buildPurchaseOrderContent(detail),
    await TicketFonts.load(),
    compress: false,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('contenido: archivo, encabezado, proveedor, entrega, partidas y '
      'totales', () {
    final content = buildPurchaseOrderContent(_order());
    expect(content.filename, 'orden-compra-OC-MATRIZ-000001.pdf');
    expect(content.headerLines, [
      'Ferretería Demo B',
      'Matriz',
      'Av. Juárez 10, Centro',
      'Tel. 55 1234 5678',
    ]);
    expect(content.mark, isNull);
    expect(content.infoLines, [
      'Fecha: ${formatPurchaseDate(DateTime.parse(purchaseDate))}',
      'Estado: Autorizada',
      'Autorizó: qa-gerente',
    ]);
    expect(content.supplierLines, [
      'Ferretería Mayorista del Norte, S.A. de C.V.',
      'Mayorista del Norte',
      'RFC: FMN020202CD2',
      'Tel. 8112345678',
    ]);
    expect(content.deliveryLines, [
      'Almacén: Principal (principal)',
      'Sucursal: Matriz',
      'Fecha esperada: 15/01/2027',
    ]);
    expect(content.lines.map((l) => l.cells), [
      [
        '1',
        'DEMOB-PIN-BL',
        'Pinza de electricista',
        '4 pza',
        r'$310.0000',
        '10.00 %',
        r'$1,116.00',
      ],
      [
        '2',
        'DEMOB-CLA-KG',
        'Clavo 2 pulgadas',
        '1.250 kg',
        r'$92.3333',
        r'$1.00',
        r'$114.42',
      ],
    ]);
    expect(content.totalLines, [
      r'Subtotal $1,355.42',
      r'Descuento -$125.00',
      r'IVA 16 %: base $1,116.00, IVA $178.56',
      r'IVA 0 %: base $114.42, IVA $0.00',
    ]);
    expect(content.total, r'Total $1,408.98');
    expect(content.notes, 'Entregar por la mañana');
  });

  test('igualdad por valor sobre todos los campos', () {
    expect(
      buildPurchaseOrderContent(_order()),
      buildPurchaseOrderContent(_order()),
    );
    expect(
      buildPurchaseOrderContent(_order()).hashCode,
      buildPurchaseOrderContent(_order()).hashCode,
    );
    expect(
      buildPurchaseOrderContent(_order()),
      isNot(buildPurchaseOrderContent(_order(status: 'draft'))),
    );
    expect(
      buildPurchaseOrderContent(_order()),
      isNot(
        buildPurchaseOrderContent(
          PurchaseOrderDetail.fromJson(purchaseOrderDetailJson()),
        ),
      ),
    );
  });

  test('el PDF en carta trae encabezado, partidas, IVA por tasa, total, '
      'notas, pie y "Página 1 de 1"', () async {
    final bytes = await buildPurchaseOrderPdf(
      buildPurchaseOrderContent(_order()),
      await TicketFonts.load(),
      compress: false,
    );
    expect(pdfPageWidth(bytes), closeTo(612, 0.5));
    final text = pdfText(bytes);
    for (final expected in [
      'Ferretería Demo B',
      'ORDEN DE COMPRA',
      'OC-MATRIZ-000001',
      'Estado: Autorizada',
      'Autorizó: qa-gerente',
      'Proveedor',
      'RFC: FMN020202CD2',
      'Entregar en',
      'Almacén: Principal (principal)',
      'DEMOB-PIN-BL',
      'Pinza de electricista',
      r'$310.0000',
      '10.00 %',
      r'$1,116.00',
      '1.250 kg',
      r'Subtotal $1,355.42',
      r'Descuento -$125.00',
      r'IVA 16 %: base $1,116.00, IVA $178.56',
      r'IVA 0 %: base $114.42, IVA $0.00',
      r'Total $1,408.98',
      'Notas: Entregar por la mañana',
      purchaseOrderPdfLegend,
      'Página 1 de 1',
    ]) {
      expect(text, contains(expected), reason: expected);
    }
    expect(text, isNot(contains('BORRADOR')));
    expect(text, isNot(contains('CANCELADA')));
  });

  test('marca BORRADOR y CANCELADA', () async {
    final draft = await _pdfTextOf(_order(status: 'draft'));
    expect(draft, contains('BORRADOR'));
    expect(draft, isNot(contains('Autorizó')));
    final cancelled = await _pdfTextOf(_order(status: 'cancelled'));
    expect(cancelled, contains('CANCELADA'));
    expect(cancelled, contains('Estado: Cancelada'));
  });

  test(
    'con muchas partidas pasa a varias páginas y repite el encabezado',
    () async {
      final detail = PurchaseOrderDetail.fromJson(
        purchaseOrderDetailJson(
          items: [
            for (var i = 1; i <= 80; i++)
              purchaseItemJson(id: 'pi-$i', line: i, sku: 'SKU-$i'),
          ],
        ),
      );
      final text = await _pdfTextOf(detail);
      expect(text, contains('SKU-80'));
      final pages = RegExp(r'Página (\d+) de (\d+)').allMatches(text).toList();
      expect(pages.length, greaterThan(1));
      expect(pages.first.group(2), '${pages.length}');
      expect(RegExp('ORDEN DE COMPRA').allMatches(text).length, pages.length);
    },
  );
}
