import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _list = AdjustmentsApi.path;
const _noDecimals = 'Esta unidad no admite decimales';

Future<(ProviderContainer, FakeInventoryBackend)> _open(
  WidgetTester tester,
  String path, {
  Map<String, dynamic>? adjustment,
  Set<String> permissions = const {'inventory.read', 'inventory.adjust'},
}) async {
  final backend = FakeInventoryBackend();
  backend.adapter
    ..on('GET', _list, (_) => FakeResponse(200, pageJson([])))
    ..on(
      'GET',
      variantOptionsPath('w-1'),
      (_) => FakeResponse(200, pageJson([variantOptionJson(onHand: '10')])),
    );
  if (adjustment != null) {
    backend.adapter.on(
      'GET',
      '$_list/${adjustment['id']}',
      (_) => FakeResponse(200, adjustment),
    );
  }
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
  // La lista (página de abajo) se monta en el último cuadro y su petición
  // sale después: se deja terminar.
  await tester.pumpAndSettle();
  return (container, backend);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Ajuste en borrador con `1.5` en una unidad de precisión 0.
Map<String, dynamic> _fractionalPza(String status) => adjustmentJson(
  status: status,
  items: [
    adjustmentItemJson(
      direction: 'inbound',
      quantity: '1.5',
      currentOnHand: status == 'draft' ? '24' : null,
    ),
  ],
);

void main() {
  testWidgets('conteo: captura la contada con la existencia de referencia y '
      'valida la precisión', (tester) async {
    final (container, backend) = await _open(
      tester,
      '/inventory/adjustments/new',
    );
    backend.adapter.on(
      'POST',
      _list,
      (_) => FakeResponse(201, adjustmentJson(reason: 'physical_count')),
    );
    expect(find.text('Nuevo ajuste'), findsWidgets);
    await _tap(tester, find.byKey(const Key('adjustment-warehouse')));
    await _tap(tester, find.text('Principal (principal)').last);
    await _tap(tester, find.byKey(const Key('adjustment-reason')));
    await _tap(tester, find.text('Conteo físico').last);
    await _tap(tester, find.byKey(const Key('adjustment-add-line')));
    expect(backend.adapter.count('GET', variantOptionsPath('w-1')), 1);
    await _tap(tester, find.byKey(const Key('picker-option-v-1')));

    expect(find.text('Existencia actual: 10 pza'), findsOneWidget);
    expect(find.byKey(const Key('line-0-quantity')), findsNothing);
    final counted = find.byKey(const Key('line-0-counted'));
    await tester.enterText(counted, '8.5');
    await tester.pumpAndSettle();
    expect(find.text(_noDecimals), findsOneWidget);
    await _tap(tester, find.byKey(const Key('adjustment-save')));
    expect(backend.adapter.count('POST', _list), 0);

    await tester.enterText(counted, '8');
    await tester.pumpAndSettle();
    expect(find.text(_noDecimals), findsNothing);
    await _tap(tester, find.byKey(const Key('adjustment-save')));
    expect(backend.adapter.last('POST', _list).data, {
      'warehouseId': 'w-1',
      'reason': 'physical_count',
      'items': [
        {'variantId': 'v-1', 'countedQuantity': '8'},
      ],
    });
    // El alta vuelve a la lista con el id del borrador y abre su detalle.
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/inventory/adjustments',
    );
  });

  testWidgets('un conteo aplicado muestra esperada, contada y diferencia', (
    tester,
  ) async {
    await _open(
      tester,
      '/inventory/adjustments/adj-1',
      adjustment: adjustmentJson(
        reason: 'physical_count',
        status: 'applied',
        items: [
          adjustmentItemJson(
            direction: 'outbound',
            quantity: '2',
            countedQuantity: '8',
            expectedQuantity: '10',
            difference: '-2',
            onHandAfter: '8',
          ),
        ],
      ),
    );
    expect(find.text('AJ-000001'), findsOneWidget);
    expect(find.text('Aplicado'), findsWidgets);
    expect(
      find.text(
        'Esperada 10 pza · Contada 8 pza · Diferencia -2 pza · '
        'Existencia después 8 pza',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('adjustment-apply')), findsNothing);
  });

  testWidgets('un borrador con "1.5" en pza se muestra 1.5 pza y la edición '
      'lo precarga sin redondear y marca la partida', (tester) async {
    await _open(
      tester,
      '/inventory/adjustments/adj-1',
      adjustment: _fractionalPza('draft'),
    );
    expect(find.text('Cantidad 1.5 pza · Entrada'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('adjustment-edit')));
    expect(find.text('Editar ajuste'), findsOneWidget);
    final quantity = find.descendant(
      of: find.byKey(const Key('line-0-quantity')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(quantity).controller.text, '1.5');
    expect(find.text(_noDecimals), findsOneWidget);
  });

  testWidgets('un ajuste cancelado con "1.5" en pza también muestra 1.5 pza', (
    tester,
  ) async {
    await _open(
      tester,
      '/inventory/adjustments/adj-1',
      adjustment: _fractionalPza('cancelled'),
    );
    expect(find.text('Cancelado'), findsWidgets);
    expect(find.text('Cantidad 1.5 pza · Entrada'), findsOneWidget);
    expect(find.byKey(const Key('adjustment-edit')), findsNothing);
  });

  testWidgets('aplicar con 409 marca la partida en rojo con el mensaje', (
    tester,
  ) async {
    const message =
        'Partida 1 (REF-600): no hay existencia suficiente; disponible 1';
    final (_, backend) = await _open(
      tester,
      '/inventory/adjustments/adj-1',
      adjustment: adjustmentJson(
        reason: 'shrinkage',
        items: [adjustmentItemJson(direction: 'outbound', quantity: '5')],
      ),
    );
    backend.adapter.on(
      'POST',
      '$_list/adj-1/apply',
      (_) => FakeResponse(
        409,
        errorJson(
          409,
          'insufficient_stock',
          message,
          extra: {'line': 1, 'sku': 'REF-600', 'available': '1'},
        ),
      ),
    );
    await _tap(tester, find.byKey(const Key('adjustment-apply')));
    expect(find.text('1 partida · 0 de entrada · 1 de salida'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('operation-confirm')));
    expect(find.byKey(const Key('adjustment-item-1-error')), findsOneWidget);
    expect(
      backend.adapter
          .last('POST', '$_list/adj-1/apply')
          .headers['Idempotency-Key'],
      'key-1',
    );
  });

  testWidgets('sin inventory.adjust no hay alta ni acciones', (tester) async {
    final (container, _) = await _open(
      tester,
      '/inventory/adjustments/adj-1',
      adjustment: _fractionalPza('draft'),
      permissions: {'inventory.read'},
    );
    expect(find.byKey(const Key('adjustment-apply')), findsNothing);
    expect(find.byKey(const Key('adjustment-edit')), findsNothing);
    container.read(appRouterProvider).go('/inventory/adjustments/new');
    await tester.pumpAndSettle();
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/inventory/adjustments',
    );
    expect(find.byKey(const Key('adjustments-new')), findsNothing);
  });
}
