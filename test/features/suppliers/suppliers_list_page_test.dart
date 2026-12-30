import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_suppliers_api.dart';
import '../../helpers/routing_http_adapter.dart';

Future<(ProviderContainer, FakeSuppliersBackend)> _open(
  WidgetTester tester, {
  Set<String> permissions = const {'suppliers.read', 'suppliers.manage'},
  FakeSuppliersBackend? backend,
}) async {
  final b = backend ?? FakeSuppliersBackend();
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...b.overrides,
  ]);
  container.read(appRouterProvider).go('/suppliers');
  await tester.pumpAndSettle();
  return (container, b);
}

Map<String, dynamic> _query(FakeSuppliersBackend b) =>
    b.adapter.last('GET', SuppliersApi.path).uri.queryParameters;

void main() {
  testWidgets('lista los activos, busca con Enter y filtra por estado', (
    tester,
  ) async {
    final (_, backend) = await _open(tester);
    expect(find.text('Mayorista del Norte'), findsOneWidget);
    expect(_query(backend)['status'], 'active');
    expect(_query(backend).containsKey('search'), isFalse);

    await tester.enterText(find.byKey(const Key('suppliers-search')), 'FMN');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_query(backend)['search'], 'FMN');

    await tester.tap(find.text('Inactivos'));
    await tester.pumpAndSettle();
    expect(_query(backend)['status'], 'inactive');
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    expect(_query(backend)['status'], 'all');
  });

  testWidgets('un proveedor inactivo muestra el chip "Inactivo"', (
    tester,
  ) async {
    final backend = FakeSuppliersBackend();
    backend.adapter.on(
      'GET',
      SuppliersApi.path,
      (_) => FakeResponse(200, {
        'items': [supplierSummaryJson(isActive: false)],
        'total': 1,
        'page': 1,
        'pageSize': 20,
      }),
    );
    await _open(tester, backend: backend);
    expect(
      find.descendant(
        of: find.byKey(const Key('supplier-row-sup-1')),
        matching: find.text('Inactivo'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('"Cargar más" pide la página siguiente', (tester) async {
    final backend = FakeSuppliersBackend();
    backend.adapter.on(
      'GET',
      SuppliersApi.path,
      (options) => FakeResponse(200, {
        'items': [
          supplierSummaryJson(
            id: 'sup-${options.uri.queryParameters['page']}',
            tradeName: 'Proveedor ${options.uri.queryParameters['page']}',
          ),
        ],
        'total': 2,
        'page': int.parse(options.uri.queryParameters['page']!),
        'pageSize': 20,
      }),
    );
    await _open(tester, backend: backend);
    expect(find.text('Proveedor 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('suppliers-load-more')));
    await tester.pumpAndSettle();
    expect(_query(backend)['page'], '2');
    expect(find.text('Proveedor 2'), findsOneWidget);
    expect(find.byKey(const Key('suppliers-load-more')), findsNothing);
  });

  testWidgets('"Nuevo proveedor" solo con suppliers.manage', (tester) async {
    await _open(tester, permissions: {'suppliers.read'});
    expect(find.byKey(const Key('suppliers-new')), findsNothing);

    final (container, _) = await _open(tester);
    await tester.tap(find.byKey(const Key('suppliers-new')));
    await tester.pumpAndSettle();
    expect(container.read(appRouterProvider).state.uri.path, '/suppliers/new');
  });

  testWidgets('tocar una fila abre el proveedor', (tester) async {
    final (container, _) = await _open(tester);
    await tester.tap(find.byKey(const Key('supplier-row-sup-1')));
    await tester.pumpAndSettle();
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/suppliers/sup-1',
    );
    expect(find.text('Editar proveedor'), findsOneWidget);
  });
}
