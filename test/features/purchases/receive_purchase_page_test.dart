import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_purchases_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _warehouseKeeper = {
  'purchases.read',
  'purchases.receive',
  'inventory.read',
  'inventory.read_costs',
};

final _confirm = find.byKey(const Key('receive-purchase-confirm'));

/// Orden parcialmente recibida: partida 1 con 2 de 4 pza pendientes y
/// partida 2 con 2.500 kg pendientes; [costs] según el permiso.
Map<String, dynamic> _order({bool costs = true}) => purchaseOrderDetailJson(
  status: 'partially_received',
  costs: costs,
  items: [
    purchaseItemJson(receivedQuantity: '2', pendingQuantity: '2', costs: costs),
    purchaseItemJson(
      id: 'pi-2',
      line: 2,
      variantId: 'v-cla',
      sku: 'DEMOB-CLA-KG',
      productName: 'Clavo',
      variantName: '1 kg',
      symbol: 'kg',
      precision: 3,
      quantity: '2.500',
      unitCost: '50.0000',
      grossAmount: '125.00',
      netAmount: '125.00',
      taxAmount: '20.00',
      totalAmount: '145.00',
      costs: costs,
    ),
  ],
  receipts: [goodsReceiptJson(costs: costs)],
);

Future<(ProviderContainer, FakePurchasesBackend)> _open(
  WidgetTester tester, {
  Set<String> permissions = _warehouseKeeper,
  bool costs = true,
  FakeResponse Function(int call)? onReceive,
}) async {
  final backend = FakePurchasesBackend();
  var calls = 0;
  backend.adapter
    ..on(
      'GET',
      purchaseOrderPath('po-1'),
      (_) => FakeResponse(200, _order(costs: costs)),
    )
    ..on(
      'POST',
      purchaseReceiptsPath('po-1'),
      (_) =>
          onReceive?.call(++calls) ??
          FakeResponse(200, receiptOperationJson(costs: costs)),
    );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go('/purchases/po-1/receive');
  await tester.pumpAndSettle();
  // La lista y el detalle de abajo cargan en el último cuadro.
  await tester.pumpAndSettle();
  return (container, backend);
}

String _text(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

bool _enabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_confirm).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.enterText(find.byKey(key), text);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('precarga cada partida con su pendiente y la condición del '
      'proveedor', (tester) async {
    await _open(tester);
    expect(_text(tester, const Key('receive-1-quantity')), '2');
    expect(_text(tester, const Key('receive-2-quantity')), '2.500');
    expect(_text(tester, const Key('payment-credit-days')), '30');
    expect(find.textContaining('Vence '), findsOneWidget);
    expect(find.byKey(const Key('receive-partial-notice')), findsNothing);
    expect(_enabled(tester), isTrue);
    expect(
      tester.widget<Text>(find.byKey(const Key('receive-1-amount'))).data,
      'Importe \$620.00 + IVA \$99.20 = \$719.20',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('receive-total'))).data,
      'Total de la recepción \$864.20',
    );
  });

  testWidgets('aviso de parcial, más que lo pendiente y todo en 0', (
    tester,
  ) async {
    await _open(tester);
    await _enter(tester, const Key('receive-1-quantity'), '1');
    expect(
      tester.widget<Text>(find.byKey(const Key('receive-partial-notice'))).data,
      'Quedará 1 partida pendiente; la orden quedará parcialmente recibida',
    );
    await _enter(tester, const Key('receive-2-quantity'), '1');
    expect(
      tester.widget<Text>(find.byKey(const Key('receive-partial-notice'))).data,
      'Quedarán 2 partidas pendientes; la orden quedará parcialmente recibida',
    );

    await _enter(tester, const Key('receive-1-quantity'), '3');
    expect(find.text('No puede pasar de lo pendiente (2 pza)'), findsOneWidget);
    expect(_enabled(tester), isFalse);

    await _enter(tester, const Key('receive-1-quantity'), '0');
    await _enter(tester, const Key('receive-2-quantity'), '0');
    expect(_enabled(tester), isFalse);
  });

  testWidgets('el resumen avisa del parcial; tras un error de red el '
      'reintento lleva la misma clave y el mismo cuerpo', (tester) async {
    final (container, backend) = await _open(
      tester,
      onReceive: (call) => call == 1
          ? const FakeResponse.networkError()
          : FakeResponse(200, receiptOperationJson()),
    );
    await _enter(tester, const Key('receive-2-quantity'), '1.25');
    await _enter(tester, const Key('invoice-folio'), 'F-200');
    await _tap(tester, _confirm);
    expect(
      find.text(
        'Quedará 1 partida pendiente; la orden quedará parcialmente recibida',
      ),
      findsWidgets,
    );
    await _tap(tester, find.byKey(const Key('operation-confirm')));
    expect(find.byKey(const Key('operation-error')), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('operation-confirm')));

    final requests = [
      for (final r in backend.adapter.requests)
        if (r.method == 'POST' && r.uri.path == purchaseReceiptsPath('po-1')) r,
    ];
    expect(requests, hasLength(2));
    expect(requests.map((r) => r.headers['Idempotency-Key']), [
      'key-1',
      'key-1',
    ]);
    expect(requests.first.data, requests.last.data);
    expect(requests.first.data, {
      'items': [
        {'itemId': 'pi-1', 'quantity': '2'},
        {'itemId': 'pi-2', 'quantity': '1.250'},
      ],
      'invoiceFolio': 'F-200',
      'paymentTerms': 'credit',
      'creditDays': 30,
    });
    expect(container.read(appRouterProvider).state.uri.path, '/purchases/po-1');
  });

  testWidgets('receipt_exceeds_pending se muestra junto a la partida', (
    tester,
  ) async {
    await _open(
      tester,
      onReceive: (_) => FakeResponse(
        409,
        errorJson(
          409,
          'receipt_exceeds_pending',
          'La partida 2 (DEMOB-CLA-KG) solo tiene 1.000 kg pendientes',
          extra: {'line': 2, 'sku': 'DEMOB-CLA-KG', 'pending': '1.000'},
        ),
      ),
    );
    await _tap(tester, _confirm);
    await _tap(tester, find.byKey(const Key('operation-confirm')));
    expect(
      tester.widget<Text>(find.byKey(const Key('receive-2-error'))).data,
      'La partida 2 (DEMOB-CLA-KG) solo tiene 1.000 kg pendientes.',
    );
  });

  testWidgets('sin inventory.read_costs solo muestra cantidades', (
    tester,
  ) async {
    final (_, backend) = await _open(
      tester,
      permissions: {'purchases.read', 'purchases.receive', 'inventory.read'},
      costs: false,
    );
    expect(_text(tester, const Key('receive-1-quantity')), '2');
    expect(find.byKey(const Key('receive-1-amount')), findsNothing);
    expect(find.byKey(const Key('receive-total')), findsNothing);
    expect(find.textContaining('\$'), findsNothing);
    await _tap(tester, _confirm);
    await _tap(tester, find.byKey(const Key('operation-confirm')));
    final body =
        backend.adapter.last('POST', purchaseReceiptsPath('po-1')).data as Map;
    expect((body['items'] as List).first.containsKey('unitCost'), isFalse);
  });

  testWidgets('sin purchases.receive la recepción lleva al detalle', (
    tester,
  ) async {
    final (container, backend) = await _open(
      tester,
      permissions: {'purchases.read', 'inventory.read'},
    );
    expect(container.read(appRouterProvider).state.uri.path, '/purchases/po-1');
    expect(backend.adapter.count('POST', purchaseReceiptsPath('po-1')), 0);
  });
}
