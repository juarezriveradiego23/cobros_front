import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/presentation/stock_list_page.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

Future<FakeInventoryBackend> _pump(
  WidgetTester tester, {
  Set<String> permissions = const {'inventory.read'},
}) async {
  useTallSurface(tester);
  final backend = FakeInventoryBackend();
  backend.adapter.on('GET', stockPath, (options) {
    final costs = permissions.contains('inventory.read_costs');
    return FakeResponse(
      200,
      pageJson([
        stockRowJson(costs: costs),
        stockRowJson(
          inventoryId: 'i-2',
          variant: variantRefJson(id: 'v-2', name: '1 kg', sku: 'FRI-KG'),
          product: productRefJson(id: 'p-2', name: 'Frijol'),
          unit: unitJsonOf(symbol: 'kg', precision: 3),
          onHand: '1250.5',
          minimum: null,
          belowMinimum: false,
          costs: costs,
        ),
      ]),
    );
  });
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(
          testUser(permissions: permissions),
        ),
        ...backend.overrides,
      ],
      child: const MaterialApp(home: StockListPage()),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

Map<String, String> _lastQuery(FakeInventoryBackend backend) =>
    backend.adapter.last('GET', stockPath).uri.queryParameters;

void main() {
  testWidgets('muestra existencia, reservado, disponible y mínimo con la '
      'precisión de la unidad', (tester) async {
    await _pump(tester);
    expect(find.text('Refresco 600 ml · Única'), findsOneWidget);
    expect(find.text('REF-600 · Principal (principal)'), findsOneWidget);
    expect(
      find.text('Existencia 24 pza · Reservado 0 pza · Disponible 24 pza'),
      findsOneWidget,
    );
    expect(find.text('Mínimo 30 pza · Bajo mínimo'), findsOneWidget);
    expect(
      find.text(
        'Existencia 1,250.500 kg · Reservado 0.000 kg · '
        'Disponible 1,250.500 kg',
      ),
      findsOneWidget,
    );
    expect(find.text('Sin mínimo'), findsOneWidget);
  });

  testWidgets('Enter en la búsqueda recarga con search (lector USB)', (
    tester,
  ) async {
    final backend = await _pump(tester);
    expect(backend.adapter.count('GET', stockPath), 1);
    expect(_lastQuery(backend), {'page': '1', 'pageSize': '20'});
    await tester.enterText(
      find.byKey(const Key('stock-search')),
      ' 7501055363063 ',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(backend.adapter.count('GET', stockPath), 2);
    expect(_lastQuery(backend), {
      'search': '7501055363063',
      'page': '1',
      'pageSize': '20',
    });
  });

  testWidgets('el almacén, "Bajo mínimo" y "Con existencia" van en la query', (
    tester,
  ) async {
    final backend = await _pump(tester);
    await tester.tap(find.byKey(const Key('stock-warehouse')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bodega (bodega)').last);
    await tester.pumpAndSettle();
    expect(_lastQuery(backend)['warehouseId'], 'w-2');
    await tester.tap(find.byKey(const Key('stock-below-minimum')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend), {
      'warehouseId': 'w-2',
      'belowMinimum': 'true',
      'page': '1',
      'pageSize': '20',
    });
    await tester.tap(find.byKey(const Key('stock-non-zero')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend)['nonZero'], 'true');
    await tester.tap(find.byKey(const Key('stock-below-minimum')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend).containsKey('belowMinimum'), isFalse);
  });

  testWidgets('sin inventory.read_costs no hay promedio ni valor', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(const Key('stock-costs-i-1')), findsNothing);
    expect(find.textContaining('Promedio'), findsNothing);
    expect(find.textContaining('Valor'), findsNothing);
  });

  testWidgets('con inventory.read_costs muestra promedio y valor', (
    tester,
  ) async {
    await _pump(
      tester,
      permissions: {'inventory.read', 'inventory.read_costs'},
    );
    expect(find.text(r'Promedio $10.5714 · Valor $253.71'), findsNWidgets(2));
  });

  testWidgets('"Existencia negativa" manda negative=true y la fila negativa '
      'dice "Negativa" en color de error', (tester) async {
    final backend = await _pump(tester);
    expect(find.text('Negativa'), findsNothing);
    backend.adapter.on(
      'GET',
      stockPath,
      (_) => FakeResponse(
        200,
        pageJson([
          {
            ...stockRowJson(
              inventoryId: 'i-3',
              onHand: '-3',
              minimum: null,
              belowMinimum: false,
            ),
            'isNegative': true,
          },
        ]),
      ),
    );
    await tester.tap(find.byKey(const Key('stock-negative')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend), {
      'negative': 'true',
      'page': '1',
      'pageSize': '20',
    });
    expect(find.byKey(const Key('stock-negative-i-3')), findsOneWidget);
    final quantities = tester.widget<Text>(
      find.byKey(const Key('stock-quantities-i-3')),
    );
    expect(quantities.data, startsWith('Existencia -3 pza'));
    final context = tester.element(find.byKey(const Key('stock-negative-i-3')));
    expect(quantities.style?.color, Theme.of(context).colorScheme.error);
    await tester.tap(find.byKey(const Key('stock-negative')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend).containsKey('negative'), isFalse);
  });

  testWidgets('"Costo pendiente" manda costPending=true y la fila dice cuánto '
      'falta costear; con 0 no hay etiqueta', (tester) async {
    final backend = await _pump(tester);
    expect(find.textContaining('Costo pendiente:'), findsNothing);
    backend.adapter.on(
      'GET',
      stockPath,
      (_) => FakeResponse(
        200,
        pageJson([
          {
            ...stockRowJson(inventoryId: 'i-3', onHand: '-2'),
            'costPendingQuantity': '2',
          },
          {...stockRowJson(inventoryId: 'i-4'), 'costPendingQuantity': '0'},
        ]),
      ),
    );
    await tester.tap(find.byKey(const Key('stock-cost-pending')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend), {
      'costPending': 'true',
      'page': '1',
      'pageSize': '20',
    });
    expect(
      tester.widget<Text>(find.byKey(const Key('stock-cost-pending-i-3'))).data,
      'Costo pendiente: 2 pza',
    );
    expect(find.byKey(const Key('stock-cost-pending-i-4')), findsNothing);
    await tester.tap(find.byKey(const Key('stock-cost-pending')));
    await tester.pumpAndSettle();
    expect(_lastQuery(backend).containsKey('costPending'), isFalse);
  });
}
