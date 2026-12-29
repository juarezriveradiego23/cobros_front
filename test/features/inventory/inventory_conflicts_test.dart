import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

/// `concurrent_update` en las acciones de almacenes y al cancelar documentos:
/// se ve el mensaje de la API (o el genérico del inventario), nunca el del
/// catálogo, que habla del producto.

const _stockMessage =
    'Otra operación modificó las existencias al mismo tiempo; vuelve a '
    'intentarlo';
const _defaultMessage =
    'Otro usuario cambió el almacén predeterminado al mismo tiempo; vuelve a '
    'intentarlo';

final String _catalogMessage = AuthFailure.messages['concurrent_update']!;

FakeResponse _conflict(String? message) => FakeResponse(409, {
  'statusCode': 409,
  'error': 'Conflict',
  'message': ?message,
  'errorCode': 'concurrent_update',
});

Future<FakeInventoryBackend> _open(
  WidgetTester tester,
  String path,
  Set<String> permissions,
  void Function(RoutingHttpAdapter adapter) routes,
) async {
  final backend = FakeInventoryBackend();
  routes(backend.adapter);
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
  // Las páginas de abajo cargan en el último cuadro.
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _expectMessage(String message) {
  expect(find.text(message), findsOneWidget);
  expect(find.text(_catalogMessage), findsNothing);
}

void main() {
  const warehousePerms = {'inventory.read', 'warehouses.manage'};

  testWidgets('desactivar un almacén muestra el mensaje de existencias', (
    tester,
  ) async {
    final backend = await _open(
      tester,
      '/inventory/warehouses',
      warehousePerms,
      (a) => a.on(
        'POST',
        '${WarehousesApi.path}/w-2/deactivate',
        (_) => _conflict(_stockMessage),
      ),
    );
    await _tap(tester, find.byKey(const Key('warehouse-toggle-w-2')));
    await _tap(tester, find.byKey(const Key('warehouse-toggle-confirm')));
    expect(
      backend.adapter.count('POST', '${WarehousesApi.path}/w-2/deactivate'),
      1,
    );
    _expectMessage('$_stockMessage.');
  });

  testWidgets('desactivar un almacén con caja activa muestra '
      'warehouse_in_use', (tester) async {
    await _open(
      tester,
      '/inventory/warehouses',
      warehousePerms,
      (a) => a.on(
        'POST',
        '${WarehousesApi.path}/w-2/deactivate',
        (_) => FakeResponse(
          409,
          errorJson(
            409,
            'warehouse_in_use',
            'Una caja activa usa este almacén',
          ),
        ),
      ),
    );
    await _tap(tester, find.byKey(const Key('warehouse-toggle-w-2')));
    await _tap(tester, find.byKey(const Key('warehouse-toggle-confirm')));
    _expectMessage(AuthFailure.messages['warehouse_in_use']!);
    expect(
      AuthFailure.messages['warehouse_in_use'],
      'Una caja activa usa este almacén; cámbiale el almacén o desactívala '
      'primero.',
    );
  });

  testWidgets('reactivar un almacén sin mensaje usa el genérico', (
    tester,
  ) async {
    await _open(tester, '/inventory/warehouses', warehousePerms, (a) {
      a
        ..on(
          'GET',
          WarehousesApi.path,
          (_) => FakeResponse(200, [
            warehouseInfoJson(
              id: 'w-2',
              code: 'bodega',
              name: 'Bodega',
              isActive: false,
              isDefault: false,
            ),
          ]),
        )
        ..on(
          'POST',
          '${WarehousesApi.path}/w-2/reactivate',
          (_) => _conflict(null),
        );
    });
    await _tap(tester, find.byKey(const Key('warehouse-toggle-w-2')));
    await _tap(tester, find.byKey(const Key('warehouse-toggle-confirm')));
    _expectMessage(InventoryFailure.concurrentUpdateMessage);
  });

  testWidgets('guardar un almacén como predeterminado muestra el mensaje del '
      'predeterminado', (tester) async {
    final backend = await _open(
      tester,
      '/inventory/warehouses',
      warehousePerms,
      (a) => a.on(
        'PATCH',
        '${WarehousesApi.path}/w-2',
        (_) => _conflict(_defaultMessage),
      ),
    );
    await _tap(tester, find.byKey(const Key('warehouse-edit-w-2')));
    await _tap(tester, find.byKey(const Key('warehouse-default')));
    await _tap(tester, find.byKey(const Key('warehouse-save')));
    expect(backend.adapter.last('PATCH', '${WarehousesApi.path}/w-2').data, {
      'isDefault': true,
    });
    _expectMessage('$_defaultMessage.');
  });

  testWidgets('cancelar un ajuste muestra el mensaje de la API', (
    tester,
  ) async {
    const path = '${AdjustmentsApi.path}/adj-1';
    final backend = await _open(
      tester,
      '/inventory/adjustments/adj-1',
      const {'inventory.read', 'inventory.adjust'},
      (a) => a
        ..on('GET', AdjustmentsApi.path, (_) => FakeResponse(200, pageJson([])))
        ..on('GET', path, (_) => FakeResponse(200, adjustmentJson()))
        ..on('POST', '$path/cancel', (_) => _conflict(_stockMessage)),
    );
    await _tap(tester, find.byKey(const Key('adjustment-cancel')));
    await _tap(tester, find.byKey(const Key('adjustment-cancel-confirm')));
    expect(backend.adapter.count('POST', '$path/cancel'), 1);
    _expectMessage('$_stockMessage.');
  });

  testWidgets('cancelar una transferencia sin mensaje usa el genérico', (
    tester,
  ) async {
    const path = '${TransfersApi.path}/tr-1';
    final backend = await _open(
      tester,
      '/inventory/transfers/tr-1',
      const {'inventory.read', 'inventory.transfer'},
      (a) => a
        ..on('GET', TransfersApi.path, (_) => FakeResponse(200, pageJson([])))
        ..on(
          'GET',
          path,
          (_) => FakeResponse(200, transferJson(status: 'draft')),
        )
        ..on('POST', '$path/cancel', (_) => _conflict(null)),
    );
    await _tap(tester, find.byKey(const Key('transfer-cancel')));
    await _tap(tester, find.byKey(const Key('transfer-cancel-confirm')));
    expect(backend.adapter.count('POST', '$path/cancel'), 1);
    _expectMessage(InventoryFailure.concurrentUpdateMessage);
  });
}
