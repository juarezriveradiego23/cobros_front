import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_purchases_api.dart';
import '../../helpers/routing_http_adapter.dart';

/// Permisos del Gerente en compras.
const _manager = {
  'purchases.read',
  'purchases.create',
  'purchases.approve',
  'purchases.receive',
  'purchases.receive_direct',
  'purchases.cancel',
  'inventory.read',
  'inventory.read_costs',
  'suppliers.read',
};

const _actions = [
  'purchase-edit',
  'purchase-authorize',
  'purchase-receive',
  'purchase-close',
  'purchase-cancel',
];

class _Harness {
  _Harness(this.container, this.backend, this.exporter, this.pdfs);

  final ProviderContainer container;
  final FakePurchasesBackend backend;
  final FakeDocumentExporter exporter;
  final List<PurchaseOrderPdfContent> pdfs;
}

Future<_Harness> _open(
  WidgetTester tester, {
  Set<String> permissions = _manager,
  Map<String, dynamic> Function(int call)? detail,
}) async {
  final backend = FakePurchasesBackend();
  var calls = 0;
  backend.adapter.on(
    'GET',
    purchaseOrderPath('po-1'),
    (_) =>
        FakeResponse(200, detail?.call(++calls) ?? purchaseOrderDetailJson()),
  );
  final exporter = FakeDocumentExporter();
  final pdfs = <PurchaseOrderPdfContent>[];
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
    documentExporterProvider.overrideWithValue(exporter),
    pdfCompressionProvider.overrideWithValue(false),
    purchaseOrderPdfBuilderProvider.overrideWithValue((
      content, {
      required compress,
    }) async {
      pdfs.add(content);
      return Uint8List.fromList([1, 2, 3]);
    }),
  ]);
  container.read(appRouterProvider).go('/purchases/po-1');
  await tester.pumpAndSettle();
  // La lista de abajo carga en el último cuadro.
  await tester.pumpAndSettle();
  return _Harness(container, backend, exporter, pdfs);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Acciones visibles, en el orden de [_actions].
List<String> _visibleActions() => [
  for (final key in _actions)
    if (find.byKey(Key(key)).evaluate().isNotEmpty) key,
];

void main() {
  testWidgets('acciones por estado (design de compras §15.3)', (tester) async {
    const expected = {
      'draft': ['purchase-edit', 'purchase-authorize', 'purchase-cancel'],
      'authorized': ['purchase-receive', 'purchase-cancel'],
      'partially_received': ['purchase-receive', 'purchase-close'],
      'received': <String>[],
      'closed': <String>[],
      'cancelled': <String>[],
    };
    for (final MapEntry(key: status, value: actions) in expected.entries) {
      await _open(
        tester,
        detail: (_) => purchaseOrderDetailJson(status: status),
      );
      expect(_visibleActions(), actions, reason: status);
      expect(find.byKey(const Key('purchase-pdf-share')), findsOneWidget);
    }
  });

  testWidgets('acciones por permiso: sin inventory.read no aparece Editar; '
      'sin costos no hay Autorizar ni PDF', (tester) async {
    await _open(tester, permissions: {..._manager}..remove('inventory.read'));
    expect(_visibleActions(), ['purchase-authorize', 'purchase-cancel']);

    await _open(
      tester,
      permissions: {..._manager}..remove('inventory.read_costs'),
      detail: (_) => purchaseOrderDetailJson(costs: false),
    );
    expect(_visibleActions(), ['purchase-cancel']);
    expect(find.byKey(const Key('purchase-pdf-share')), findsNothing);
    expect(find.byKey(const Key('purchase-item-1-costs')), findsNothing);
    expect(find.byKey(const Key('purchase-totals-total')), findsNothing);

    await _open(
      tester,
      permissions: {'purchases.read', 'inventory.read_costs'},
      detail: (_) => purchaseOrderDetailJson(status: 'authorized'),
    );
    expect(_visibleActions(), isEmpty);
  });

  testWidgets('muestra partidas, totales por tasa, historial y el chip '
      '"Inactivo"', (tester) async {
    await _open(
      tester,
      detail: (_) => purchaseOrderDetailJson(
        status: 'partially_received',
        items: [
          purchaseItemJson(
            receivedQuantity: '2',
            pendingQuantity: '2',
            isActive: false,
          ),
        ],
        receipts: [goodsReceiptJson()],
      ),
    );
    expect(find.text('OC-MATRIZ-000001'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('purchase-item-1-quantities')))
          .data,
      'Pedida 4 pza · Recibida 2 pza · Pendiente 2 pza',
    );
    expect(find.byKey(const Key('purchase-item-1-inactive')), findsOneWidget);
    expect(find.text('IVA 16 %: base \$1,240.00, IVA \$198.40'), findsWidgets);
    expect(find.text('Total \$1,438.40'), findsOneWidget);
    expect(find.text('Creada: Borrador'), findsOneWidget);
    expect(find.text('RC-MATRIZ-000001'), findsOneWidget);
    expect(
      find.text('Crédito 30 días · vence 29/01/2027 · Pendiente de pago'),
      findsOneWidget,
    );
  });

  testWidgets('autorizar manda la versión mostrada con la clave', (
    tester,
  ) async {
    final h = await _open(
      tester,
      detail: (call) => purchaseOrderDetailJson(
        status: call == 1 ? 'draft' : 'authorized',
        version: 3,
      ),
    );
    h.backend.adapter.on(
      'POST',
      purchaseAuthorizePath('po-1'),
      (_) => FakeResponse(200, purchaseOrderDetailJson(status: 'authorized')),
    );
    await _tap(tester, find.byKey(const Key('purchase-authorize')));
    expect(find.text('Versión revisada: 3'), findsOneWidget);
    expect(find.text('1 partida · Total \$1,438.40'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('operation-confirm')));

    final request = h.backend.adapter.last(
      'POST',
      purchaseAuthorizePath('po-1'),
    );
    expect(request.data, {'version': 3});
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(find.text('Autorizada'), findsWidgets);
    expect(_visibleActions(), ['purchase-receive', 'purchase-cancel']);
  });

  testWidgets('409 purchase_order_changed recarga el detalle y avisa', (
    tester,
  ) async {
    final h = await _open(
      tester,
      detail: (call) => purchaseOrderDetailJson(version: call),
    );
    h.backend.adapter.on(
      'POST',
      purchaseAuthorizePath('po-1'),
      (_) => FakeResponse(
        409,
        errorJson(409, 'purchase_order_changed', 'La orden cambió'),
      ),
    );
    final before = h.backend.adapter.count('GET', purchaseOrderPath('po-1'));
    await _tap(tester, find.byKey(const Key('purchase-authorize')));
    await _tap(tester, find.byKey(const Key('operation-confirm')));

    expect(
      h.backend.adapter.count('GET', purchaseOrderPath('po-1')),
      before + 1,
    );
    expect(
      find.text('La orden cambió; revísala antes de autorizar'),
      findsOneWidget,
    );
    // La siguiente autorización usa la versión recargada y otra clave.
    await _tap(tester, find.byKey(const Key('purchase-authorize')));
    expect(find.text('Versión revisada: ${before + 1}'), findsOneWidget);
  });

  testWidgets('cancelar pide el motivo y luego confirma', (tester) async {
    final h = await _open(tester);
    h.backend.adapter.on(
      'POST',
      purchaseCancelPath('po-1'),
      (_) => FakeResponse(200, purchaseOrderDetailJson(status: 'cancelled')),
    );
    await _tap(tester, find.byKey(const Key('purchase-cancel')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('reason-next')))
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('reason-input')),
      '  El proveedor no surte  ',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const Key('reason-next')));
    expect(find.text('Motivo: El proveedor no surte'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('operation-confirm')));

    final request = h.backend.adapter.last('POST', purchaseCancelPath('po-1'));
    expect(request.data, {'reason': 'El proveedor no surte'});
    expect(request.headers['Idempotency-Key'], 'key-1');
  });

  testWidgets('cerrar una orden parcialmente recibida', (tester) async {
    final h = await _open(
      tester,
      detail: (_) => purchaseOrderDetailJson(status: 'partially_received'),
    );
    h.backend.adapter.on(
      'POST',
      purchaseClosePath('po-1'),
      (_) => FakeResponse(200, purchaseOrderDetailJson(status: 'closed')),
    );
    await _tap(tester, find.byKey(const Key('purchase-close')));
    await tester.enterText(find.byKey(const Key('reason-input')), 'Faltante');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('reason-next')));
    await _tap(tester, find.byKey(const Key('operation-confirm')));
    expect(h.backend.adapter.last('POST', purchaseClosePath('po-1')).data, {
      'reason': 'Faltante',
    });
  });

  testWidgets('PDF con el contenido de la orden y WhatsApp con los teléfonos '
      'sugeridos', (tester) async {
    final h = await _open(tester);
    expect(h.pdfs.single.filename, 'orden-compra-OC-MATRIZ-000001.pdf');

    await _tap(tester, find.byKey(const Key('purchase-pdf-save')));
    expect(
      h.exporter.saved.single.filename,
      'orden-compra-OC-MATRIZ-000001.pdf',
    );

    await _tap(tester, find.byKey(const Key('purchase-whatsapp')));
    expect(find.text('Proveedor · 8112345678'), findsOneWidget);
    expect(find.text('Laura Méndez · 8187654321'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('whatsapp-suggestion-1')));
    await _tap(tester, find.byKey(const Key('whatsapp-send')));
    final uri = h.exporter.openedUrls.single;
    expect(uri.toString(), startsWith('https://wa.me/528187654321?text='));
    expect(
      uri.queryParameters['text'],
      contains('Orden de compra OC-MATRIZ-000001'),
    );
  });

  testWidgets('Recibir abre la recepción', (tester) async {
    final h = await _open(
      tester,
      detail: (_) => purchaseOrderDetailJson(status: 'authorized'),
    );
    await _tap(tester, find.byKey(const Key('purchase-receive')));
    expect(
      h.container.read(appRouterProvider).state.uri.path,
      '/purchases/po-1/receive',
    );
  });
}
