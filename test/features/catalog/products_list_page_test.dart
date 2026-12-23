import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/products_list_page.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_catalog_api.dart';

Future<void> _pump(
  WidgetTester tester, {
  Set<String> permissions = const {'products.read'},
  FakeCatalogApi? api,
  bool settle = true,
}) async {
  useTallSurface(tester);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(
          testUser(permissions: permissions),
        ),
        catalogApiProvider.overrideWithValue(api ?? FakeCatalogApi()),
        taxonomyApiProvider.overrideWithValue(FakeTaxonomyApi()),
      ],
      child: const MaterialApp(home: ProductsListPage()),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('muestra precio único, rango y "Sin precio"', (tester) async {
    await _pump(
      tester,
      api: FakeCatalogApi(
        summaries: [
          sampleSummary(id: 'a', name: 'Refresco'),
          sampleSummary(
            id: 'b',
            name: 'Playera',
            priceMin: '149.00',
            priceMax: '159.00',
          ),
          sampleSummary(id: 'c', name: 'Clavos', priceMin: null),
        ],
      ),
    );

    expect(find.text(r'REF-600 · $99.90'), findsOneWidget);
    expect(find.text(r'REF-600 · $149.00 – $159.00'), findsOneWidget);
    expect(find.text('REF-600 · Sin precio'), findsOneWidget);
    expect(find.text('Activo'), findsNWidgets(3));
  });

  testWidgets('Enter en la búsqueda recarga con search (lector USB)', (
    tester,
  ) async {
    final api = FakeCatalogApi();
    await _pump(tester, api: api);
    expect(api.listCalls.single.search, '');

    await tester.enterText(
      find.byKey(const Key('products-search')),
      ' 7501055363063 ',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(api.listCalls, hasLength(2));
    expect(api.listCalls.last.search, '7501055363063');
    expect(api.listCalls.last.page, 1);
  });

  testWidgets('una búsqueda con una carga pendiente descarta la respuesta '
      'vieja y manda la consulta nueva', (tester) async {
    ProductPage page(ProductSummary item) =>
        ProductPage(items: [item], total: 1, page: 1, pageSize: 20);
    final pending = Completer<ProductPage>();
    final api = FakeCatalogApi()
      ..onList = (call) => call.search == ''
          ? pending.future
          : Future.value(page(sampleSummary(id: 'n', name: 'Nuevo')));
    await _pump(tester, api: api, settle: false);
    await tester.pump();
    expect(api.listCalls.single.search, '');

    await tester.enterText(find.byKey(const Key('products-search')), 'nuevo');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect([for (final c in api.listCalls) c.search], ['', 'nuevo']);
    expect(find.text('Nuevo'), findsOneWidget);

    pending.complete(page(sampleSummary(id: 'v', name: 'Viejo')));
    await tester.pumpAndSettle();
    expect(find.text('Viejo'), findsNothing);
    expect(find.text('Nuevo'), findsOneWidget);
    expect(api.listCalls, hasLength(2));
  });

  testWidgets('filtros de categoría, marca y estado', (tester) async {
    final api = FakeCatalogApi();
    await _pump(tester, api: api);
    expect(api.listCalls.single.status, CatalogStatus.active);

    await _tap(tester, find.byKey(const Key('products-category')));
    await _tap(tester, find.text('Bebidas › Refrescos').last);
    expect(api.listCalls.last.categoryId, 'cat-1');

    await _tap(tester, find.byKey(const Key('products-brand')));
    await _tap(tester, find.text('Cola').last);
    expect(api.listCalls.last.brandId, 'brand-1');
    expect(api.listCalls.last.categoryId, 'cat-1');

    await _tap(tester, find.text('Inactivos'));
    expect(api.listCalls.last.status, CatalogStatus.inactive);
    await _tap(tester, find.text('Todos'));
    expect(api.listCalls.last.status, CatalogStatus.all);
  });

  testWidgets('"Cargar más" pide page=2 con pageSize 20', (tester) async {
    final api = FakeCatalogApi(
      pageSize: 2,
      summaries: [
        sampleSummary(id: 'a', name: 'Uno'),
        sampleSummary(id: 'b', name: 'Dos'),
        sampleSummary(id: 'c', name: 'Tres'),
      ],
    );
    await _pump(tester, api: api);
    expect(find.text('Tres'), findsNothing);

    await _tap(tester, find.byKey(const Key('products-load-more')));

    expect([for (final c in api.listCalls) c.page], [1, 2]);
    expect(api.listCalls.every((c) => c.pageSize == 20), isTrue);
    expect(find.text('Tres'), findsOneWidget);
    expect(find.byKey(const Key('products-load-more')), findsNothing);
  });

  testWidgets('sin products.create no hay "Nuevo producto"', (tester) async {
    await _pump(tester);
    expect(find.text('Nuevo producto'), findsNothing);
  });

  testWidgets('con products.create aparece "Nuevo producto"', (tester) async {
    await _pump(tester, permissions: {'products.read', 'products.create'});
    expect(find.text('Nuevo producto'), findsOneWidget);
  });

  testWidgets('AC 37: sin botón de cámara en Linux y con él en Android', (
    tester,
  ) async {
    try {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await _pump(tester);
      expect(find.byKey(const Key('products-scan')), findsNothing);
      expect(find.byKey(const Key('products-search')), findsOneWidget);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await tester.pumpWidget(const SizedBox());
      await _pump(tester);
      expect(find.byKey(const Key('products-scan')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
