import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_catalog_api.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

final String _stock = productStockPath('p-1');

Future<FakeInventoryBackend> _open(
  WidgetTester tester,
  Set<String> permissions,
) async {
  final backend = FakeInventoryBackend();
  backend.adapter.on(
    'GET',
    _stock,
    (_) => FakeResponse(200, productStockJson()),
  );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    catalogApiProvider.overrideWithValue(FakeCatalogApi()),
    taxonomyApiProvider.overrideWithValue(FakeTaxonomyApi()),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go('/products/p-1');
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('con inventory.read muestra las existencias por almacén con '
      'una sola petición', (tester) async {
    final backend = await _open(tester, {'products.read', 'inventory.read'});
    final section = find.byKey(const Key('product-stock'));
    await tester.scrollUntilVisible(
      section,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Existencia 24 pza · Disponible 24 pza · Mínimo 30 pza'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('product-stock-kardex-v-1-w-1')),
      findsOneWidget,
    );
    expect(backend.adapter.count('GET', _stock), 1);
  });

  testWidgets('sin inventory.read no se dibuja ni se pide', (tester) async {
    final backend = await _open(tester, {'products.read'});
    expect(find.text('Detalle del producto'), findsOneWidget);
    expect(find.byKey(const Key('product-stock')), findsNothing);
    expect(backend.adapter.count('GET', _stock), 0);
  });
}
