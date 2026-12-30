import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_sales_api.dart';

final String _kardex = kardexPath('v-1', 'w-1');

Future<(ProviderContainer, FakeInventoryBackend)> _open(
  WidgetTester tester, {
  Set<String> permissions = const {'inventory.read'},
}) async {
  final backend = FakeInventoryBackend();
  backend.adapter
    ..on(
      'GET',
      _kardex,
      (_) => FakeResponse(
        200,
        kardexPageJson(
          items: [
            kardexEntryJson(
              id: 'm-2',
              sequence: 2,
              type: 'adjustment_out',
              direction: 'outbound',
              quantity: '-2',
              onHandAfter: '24',
              document: {
                'type': 'adjustment',
                'id': 'adj-2',
                'folio': 'AJ-000002',
              },
            ),
            kardexEntryJson(onHandAfter: '26', document: null),
          ],
        ),
      ),
    )
    ..on(
      'PUT',
      minimumPath('v-1', 'w-1'),
      (_) => FakeResponse(200, stockEntryJson(minimum: '10')),
    );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go('/inventory/kardex/v-1/w-1');
  await tester.pumpAndSettle();
  return (container, backend);
}

void main() {
  testWidgets('pide order=desc y muestra saldo, tipos, folio y usuario', (
    tester,
  ) async {
    final (_, backend) = await _open(tester);
    expect(backend.adapter.last('GET', _kardex).uri.queryParameters, {
      'order': 'desc',
      'page': '1',
      'pageSize': '20',
    });
    expect(find.text('Existencia 24 pza · Disponible 24 pza'), findsOneWidget);
    expect(find.text('Mínimo 30 pza'), findsOneWidget);
    expect(find.text('Ajuste de salida'), findsOneWidget);
    expect(find.text('AJ-000002'), findsOneWidget);
    expect(find.text('-2 pza'), findsOneWidget);
    expect(find.text('+5 pza'), findsOneWidget);
    expect(find.text('Saldo 26 pza'), findsOneWidget);
    expect(find.textContaining('admin'), findsNWidgets(2));
    // Sin inventory.adjust no hay botón de mínimo.
    expect(find.byKey(const Key('kardex-minimum')), findsNothing);
  });

  testWidgets('el selector de fechas sale en español y el rango elegido va en '
      'from/to con dayRangeToQuery', (tester) async {
    final (_, backend) = await _open(tester);
    await tester.tap(find.byKey(const Key('kardex-dates')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona un período'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
    expect(find.text('Select range'), findsNothing);
    expect(find.text('Save'), findsNothing);

    // Captura del rango por texto (modo de entrada del selector).
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(TextField).first),
    );
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month, now.day);
    await tester.enterText(
      find.byType(TextField).at(0),
      localizations.formatCompactDate(start),
    );
    await tester.enterText(
      find.byType(TextField).at(1),
      localizations.formatCompactDate(end),
    );
    await tester.tap(find.text(localizations.okButtonLabel));
    await tester.pumpAndSettle();

    final expected = dayRangeToQuery(start, end);
    final query = backend.adapter.last('GET', _kardex).uri.queryParameters;
    expect(query['from'], expected.from);
    expect(query['to'], expected.to);
    expect(query['order'], 'desc');
    expect(backend.adapter.count('GET', _kardex), 2);
  });

  testWidgets('con inventory.adjust el mínimo se guarda y vacío lo quita', (
    tester,
  ) async {
    final (_, backend) = await _open(
      tester,
      permissions: {'inventory.read', 'inventory.adjust'},
    );
    final path = minimumPath('v-1', 'w-1');
    await tester.tap(find.byKey(const Key('kardex-minimum')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('minimum-quantity'));
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      '30',
    );
    await tester.enterText(field, '1.5');
    await tester.pumpAndSettle();
    expect(find.text('Esta unidad no admite decimales'), findsOneWidget);
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.count('PUT', path), 0);

    await tester.enterText(field, '10');
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.last('PUT', path).data, {'minimumQuantity': '10'});
    expect(find.byKey(const Key('minimum-quantity')), findsNothing);

    await tester.tap(find.byKey(const Key('kardex-minimum')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('minimum-quantity')), '');
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.last('PUT', path).data, {'minimumQuantity': null});
  });

  testWidgets('sin inventory.read la ruta lleva al inicio', (tester) async {
    final (container, backend) = await _open(tester, permissions: {});
    expect(container.read(appRouterProvider).state.uri.path, '/');
    expect(backend.adapter.count('GET', _kardex), 0);
  });

  group('movimientos de venta (design §16.11)', () {
    setUpAll(preloadTicketFonts);

    Future<ProviderContainer> openSaleKardex(
      WidgetTester tester,
      Set<String> permissions,
    ) async {
      final backend = FakeInventoryBackend();
      backend.adapter.on(
        'GET',
        _kardex,
        (_) => FakeResponse(
          200,
          kardexPageJson(
            items: [
              kardexEntryJson(
                id: 'm-4',
                sequence: 4,
                type: 'sale_cancellation',
                quantity: '2',
                onHandAfter: '24',
                document: {
                  'type': 'sale',
                  'id': 'sale-1',
                  'folio': 'MATRIZ-000123',
                },
              ),
              kardexEntryJson(
                id: 'm-3',
                sequence: 3,
                type: 'sale',
                direction: 'outbound',
                quantity: '-2',
                onHandAfter: '22',
                document: {
                  'type': 'sale',
                  'id': 'sale-1',
                  'folio': 'MATRIZ-000123',
                },
              ),
            ],
          ),
        ),
      );
      final sales = FakeSalesBackend();
      sales.adapter.on(
        'GET',
        salePath('sale-1'),
        (_) => FakeResponse(200, saleDetailJson()),
      );
      final container = await pumpCobrosApp(tester, [
        ...authOverrides(
          FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
        ),
        ...backend.overrides,
        salesApiProvider.overrideWithValue(SalesApi(sales.dio)),
        documentExporterProvider.overrideWithValue(FakeDocumentExporter()),
        pdfCompressionProvider.overrideWithValue(false),
      ]);
      container.read(appRouterProvider).go('/inventory/kardex/v-1/w-1');
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('"Venta" y "Cancelación de venta"; sin sales.read el folio no '
        'es un enlace', (tester) async {
      await openSaleKardex(tester, {'inventory.read'});
      expect(find.text('Venta'), findsOneWidget);
      expect(find.text('Cancelación de venta'), findsOneWidget);
      expect(find.text('MATRIZ-000123'), findsNWidgets(2));
      expect(find.byKey(const Key('kardex-document-m-3')), findsNothing);
      expect(find.byKey(const Key('kardex-document-m-4')), findsNothing);
    });

    testWidgets('con sales.read el folio abre /sales/<id>', (tester) async {
      final container = await openSaleKardex(tester, {
        'inventory.read',
        'sales.read',
      });
      await tester.tap(find.byKey(const Key('kardex-document-m-3')));
      await tester.pumpAndSettle();
      expect(container.read(appRouterProvider).state.uri.path, '/sales/sale-1');
      expect(find.byKey(const Key('sale-status')), findsOneWidget);
    });
  });

  group('recepción de compra', () {
    Future<void> openReceiptKardex(
      WidgetTester tester,
      Set<String> permissions,
    ) async {
      final backend = FakeInventoryBackend();
      backend.adapter.on(
        'GET',
        _kardex,
        (_) => FakeResponse(
          200,
          kardexPageJson(
            items: [
              kardexEntryJson(
                id: 'm-5',
                sequence: 5,
                type: 'purchase_receipt',
                quantity: '2',
                onHandAfter: '26',
                document: {
                  'type': 'purchase_receipt',
                  'id': 'gr-1',
                  'folio': 'RC-MATRIZ-000001',
                  'purchaseOrder': {'id': 'po-1', 'folio': 'OC-MATRIZ-000001'},
                },
              ),
            ],
          ),
        ),
      );
      final container = await pumpCobrosApp(tester, [
        ...authOverrides(
          FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
        ),
        ...backend.overrides,
      ]);
      container.read(appRouterProvider).go('/inventory/kardex/v-1/w-1');
      await tester.pumpAndSettle();
    }

    testWidgets('"Recepción de compra" con "RC-… (OC-…)"; sin purchases.read '
        'no es enlace', (tester) async {
      await openReceiptKardex(tester, {'inventory.read'});
      expect(find.text('Recepción de compra'), findsOneWidget);
      expect(find.text('RC-MATRIZ-000001 (OC-MATRIZ-000001)'), findsOneWidget);
      expect(find.byKey(const Key('kardex-document-m-5')), findsNothing);
    });

    testWidgets('con purchases.read el folio es un enlace', (tester) async {
      await openReceiptKardex(tester, {'inventory.read', 'purchases.read'});
      final link = find.byKey(const Key('kardex-document-m-5'));
      expect(link, findsOneWidget);
      expect(
        find.descendant(
          of: link,
          matching: find.text('RC-MATRIZ-000001 (OC-MATRIZ-000001)'),
        ),
        findsOneWidget,
      );
    });
  });

  group('costo de lo vendido sin existencia', () {
    const sale = {'type': 'sale', 'id': 'sale-2', 'folio': 'MATRIZ-000002'};
    Map<String, dynamic> link(
      String movementId,
      int sequence,
      String type,
      Map<String, dynamic> document,
      String quantity,
      String unitCost,
      String amount,
    ) => {
      'movementId': movementId,
      'sequence': sequence,
      'type': type,
      'document': document,
      'quantity': quantity,
      'unitCost': unitCost,
      'amount': amount,
    };
    final adjustment3 = link(
      'm-3',
      3,
      'adjustment_in',
      {'type': 'adjustment', 'id': 'adj-3', 'folio': 'AJ-000003'},
      '2',
      '10.0000',
      '20.00',
    );
    final adjustment4 = link(
      'm-4',
      4,
      'adjustment_in',
      {'type': 'adjustment', 'id': 'adj-4', 'folio': 'AJ-000004'},
      '3',
      '12.0000',
      '36.00',
    );
    Map<String, dynamic> saleRow({
      required String pending,
      Map<String, dynamic>? resolution,
      bool costs = false,
    }) => {
      ...kardexEntryJson(
        id: 'm-1',
        type: 'sale',
        direction: 'outbound',
        quantity: '-5',
        onHandAfter: '-5',
        document: sale,
      ),
      if (costs) 'unitCost': null,
      if (costs) 'averageCostAfter': null,
      'costPendingQuantity': pending,
      if (costs) 'costResolution': resolution,
    };

    Future<ProviderContainer> openWith(
      WidgetTester tester,
      List<Map<String, dynamic>> items, {
      Set<String> permissions = const {'inventory.read'},
      String balancePending = '0',
    }) async {
      final backend = FakeInventoryBackend();
      backend.adapter.on(
        'GET',
        _kardex,
        (_) => FakeResponse(
          200,
          kardexPageJson(
            items: items,
            balance: {
              ...stockEntryJson(onHand: '-5'),
              'costPendingQuantity': balancePending,
            },
          ),
        ),
      );
      final container = await pumpCobrosApp(tester, [
        ...authOverrides(
          FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
        ),
        ...backend.overrides,
      ]);
      container.read(appRouterProvider).go('/inventory/kardex/v-1/w-1');
      await tester.pumpAndSettle();
      return container;
    }

    String? textOf(WidgetTester tester, Key key) =>
        tester.widget<Text>(find.byKey(key)).data;

    testWidgets('pendiente sin costos: cuánto falta en la venta y en el '
        'saldo, sin el detalle del costo', (tester) async {
      await openWith(tester, [saleRow(pending: '5')], balancePending: '5');
      expect(
        textOf(tester, const Key('kardex-cost-pending-m-1')),
        'Costo pendiente: 5 pza',
      );
      expect(
        textOf(tester, const Key('kardex-cost-pending')),
        'Costo pendiente: 5 pza',
      );
      expect(find.byKey(const Key('kardex-cost-resolution-m-1')), findsNothing);
    });

    testWidgets('parcial: lo resuelto con el folio de la entrada y lo que '
        'falta', (tester) async {
      await openWith(
        tester,
        [
          saleRow(
            pending: '3',
            costs: true,
            resolution: {
              'status': 'partial',
              'resolvedQuantity': '2',
              'pendingQuantity': '3',
              'unitCost': null,
              'sources': [adjustment3],
            },
          ),
        ],
        permissions: {'inventory.read', 'inventory.read_costs'},
        balancePending: '3',
      );
      final resolution = find.byKey(const Key('kardex-cost-resolution-m-1'));
      expect(
        find.descendant(
          of: resolution,
          matching: find.text('Resuelto 2 pza · de'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: resolution, matching: find.text('AJ-000003')),
        findsOneWidget,
      );
      expect(
        textOf(tester, const Key('kardex-cost-pending-m-1')),
        'Costo pendiente: 3 pza',
      );
    });

    testWidgets('resuelta: costo resuelto y de qué entradas; el folio abre la '
        'entrada', (tester) async {
      final container = await openWith(
        tester,
        [
          saleRow(
            pending: '0',
            costs: true,
            resolution: {
              'status': 'resolved',
              'resolvedQuantity': '5',
              'pendingQuantity': '0',
              'unitCost': '11.2000',
              'sources': [adjustment3, adjustment4],
            },
          ),
        ],
        permissions: {'inventory.read', 'inventory.read_costs'},
      );
      final resolution = find.byKey(const Key('kardex-cost-resolution-m-1'));
      expect(
        find.descendant(
          of: resolution,
          matching: find.text(r'Costo resuelto $11.2000 · de'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('kardex-cost-pending-m-1')), findsNothing);
      expect(find.byKey(const Key('kardex-cost-pending')), findsNothing);
      await tester.tap(find.byKey(const Key('kardex-cost-link-m-1-m-4')));
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        '/inventory/adjustments/adj-4',
      );
    });

    testWidgets('la entrada dice qué venta costeó; sin sales.read el folio '
        'no es enlace', (tester) async {
      await openWith(
        tester,
        [
          {
            ...kardexEntryJson(id: 'm-3', sequence: 3, costs: true),
            'costPendingQuantity': null,
            'costResolution': null,
            'resolves': [link('m-1', 1, 'sale', sale, '2', '12.0000', '24.00')],
          },
        ],
        permissions: {'inventory.read', 'inventory.read_costs'},
      );
      final row = find.byKey(const Key('kardex-resolves-m-3-m-1'));
      for (final text in ['Costeó', 'MATRIZ-000002', r'(2 pza a $12.0000)']) {
        expect(
          find.descendant(of: row, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(find.byKey(const Key('kardex-cost-link-m-3-m-1')), findsNothing);
    });
  });
}
