import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _transfer = '${TransfersApi.path}/tr-1';
const _receive = '$_transfer/receive';
final _confirm = find.byKey(const Key('receive-confirm'));

Future<(ProviderContainer, FakeInventoryBackend)> _open(
  WidgetTester tester, {
  Set<String> permissions = const {'inventory.read', 'inventory.transfer'},
}) async {
  final backend = FakeInventoryBackend();
  backend.adapter
    ..on('GET', TransfersApi.path, (_) => FakeResponse(200, pageJson([])))
    ..on(
      'GET',
      _transfer,
      (_) => FakeResponse(
        200,
        transferJson(
          items: [
            transferItemJson(),
            transferItemJson(
              id: 'ti-2',
              line: 2,
              variant: variantRefJson(id: 'v-2', name: '1 kg', sku: 'FRI-KG'),
              symbol: 'kg',
              precision: 3,
              quantity: '2.500',
            ),
          ],
        ),
      ),
    )
    ..on(
      'POST',
      _receive,
      (_) => FakeResponse(200, operationJson(transferJson(status: 'received'))),
    );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go('/inventory/transfers/tr-1/receive');
  await tester.pumpAndSettle();
  // Las páginas de abajo (lista y detalle) cargan en el último cuadro.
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

void main() {
  testWidgets('precarga cada partida con la enviada y sin faltante', (
    tester,
  ) async {
    await _open(tester);
    expect(_text(tester, const Key('receive-1-quantity')), '5');
    expect(_text(tester, const Key('receive-2-quantity')), '2.500');
    expect(find.text('Faltante 0 pza'), findsOneWidget);
    expect(find.text('Faltante 0.000 kg'), findsOneWidget);
    expect(_enabled(tester), isTrue);
  });

  testWidgets('el faltante se calcula al cambiar la recibida y una recibida '
      'mayor que la enviada deshabilita "Confirmar recepción"', (tester) async {
    await _open(tester);
    await tester.enterText(find.byKey(const Key('receive-2-quantity')), '1.25');
    await tester.pumpAndSettle();
    expect(find.text('Faltante 1.250 kg'), findsOneWidget);
    expect(_enabled(tester), isTrue);

    await tester.enterText(find.byKey(const Key('receive-1-quantity')), '6');
    await tester.pumpAndSettle();
    expect(find.text('No puede pasar de la enviada (5 pza)'), findsOneWidget);
    expect(_enabled(tester), isFalse);

    await tester.enterText(find.byKey(const Key('receive-1-quantity')), '1.5');
    await tester.pumpAndSettle();
    expect(find.text('Esta unidad no admite decimales'), findsWidgets);
    expect(_enabled(tester), isFalse);
  });

  testWidgets('confirmar manda las recibidas con la precisión y la clave', (
    tester,
  ) async {
    final (container, backend) = await _open(tester);
    await tester.enterText(find.byKey(const Key('receive-1-quantity')), '4');
    await tester.enterText(find.byKey(const Key('receive-2-quantity')), '2.5');
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(find.text('2 partidas · 1 con faltante'), findsOneWidget);
    expect(find.text('Partida 1 (REF-600): faltante 1 pza'), findsOneWidget);
    await tester.tap(find.byKey(const Key('operation-confirm')));
    await tester.pumpAndSettle();

    final request = backend.adapter.last('POST', _receive);
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(request.data, {
      'items': [
        {'itemId': 'ti-1', 'receivedQuantity': '4'},
        {'itemId': 'ti-2', 'receivedQuantity': '2.500'},
      ],
    });
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/inventory/transfers/tr-1',
    );
  });

  testWidgets('sin inventory.transfer la recepción lleva a la lista', (
    tester,
  ) async {
    final (container, backend) = await _open(
      tester,
      permissions: {'inventory.read'},
    );
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/inventory/transfers',
    );
    expect(backend.adapter.count('POST', _receive), 0);
  });
}
