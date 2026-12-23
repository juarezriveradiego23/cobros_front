import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/product_detail_page.dart';
import 'package:cobros_front/features/catalog/presentation/product_form_page.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/variant_draft_editor.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_catalog_api.dart';

const Set<String> _admin = {
  'products.read',
  'products.create',
  'products.update',
  'products.deactivate',
  'prices.update',
};

/// Almacenista: alta y edición sin precios, perfil ni desactivaciones.
const Set<String> _warehouse = {
  'products.read',
  'products.create',
  'products.update',
};

/// Resultados con los que cierran las pantallas abiertas desde '/'.
class _Results {
  String? created;
  bool? edited;
}

/// Monta un router mínimo: '/' abre el alta o la edición con `push` (como la
/// lista y el detalle) y guarda el resultado del `pop`.
Future<_Results> _pump(
  WidgetTester tester, {
  required Set<String> permissions,
  required FakeCatalogApi api,
  String initialLocation = '/',
}) async {
  tester.view.physicalSize = const Size(1000, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final results = _Results();
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Column(
            children: [
              TextButton(
                onPressed: () async => results.created = await context
                    .push<String>('/products/new'),
                child: const Text('abrir alta'),
              ),
              TextButton(
                onPressed: () async => results.edited = await context
                    .push<bool>('/products/p-1/edit'),
                child: const Text('abrir edición'),
              ),
            ],
          ),
        ),
      ),
      GoRoute(
        path: '/products/new',
        builder: (context, state) => const ProductFormPage(),
      ),
      GoRoute(
        path: '/products/:id',
        builder: (context, state) =>
            ProductDetailPage(productId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) =>
                ProductFormPage(productId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(
          testUser(permissions: permissions),
        ),
        catalogApiProvider.overrideWithValue(api),
        taxonomyApiProvider.overrideWithValue(FakeTaxonomyApi()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return results;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Nombre y unidad (los obligatorios del alta).
Future<void> _fillBasics(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('product-name')), 'Clavos');
  await _tap(tester, find.byKey(const Key('product-unit')));
  await _tap(tester, find.text('Pieza (pza)').last);
}

Finder _under(String key, String text) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

void main() {
  group('alta', () {
    testWidgets('desglose en vivo: 99.90 con IVA 16 % y con IVA 8 %', (
      tester,
    ) async {
      await _pump(tester, permissions: _admin, api: FakeCatalogApi());
      await _tap(tester, find.text('abrir alta'));

      await tester.enterText(find.byKey(const Key('variant-0-price')), '99.90');
      await tester.pumpAndSettle();
      expect(find.text(r'Base $86.12'), findsOneWidget);
      expect(find.text(r'IVA 16 % $13.78'), findsOneWidget);
      expect(find.text(r'Total $99.90'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('product-tax-profile')));
      await _tap(tester, find.text(TaxProfile.iva8.label).last);

      expect(find.text(r'Base $92.50'), findsOneWidget);
      expect(find.text(r'IVA 8 % $7.40'), findsOneWidget);
    });

    testWidgets(
      'sin prices.update no hay precio y el perfil está deshabilitado',
      (tester) async {
        await _pump(tester, permissions: _warehouse, api: FakeCatalogApi());
        await _tap(tester, find.text('abrir alta'));

        expect(find.byKey(const Key('variant-0-price')), findsNothing);
        expect(find.text(noPricePermissionMessage), findsOneWidget);
        final profile = tester.widget<DropdownMenu<TaxProfile>>(
          find.byKey(const Key('product-tax-profile')),
        );
        expect(profile.enabled, isFalse);
      },
    );

    testWidgets('al guardar cierra con el id nuevo; sin permiso no manda '
        'taxProfile ni price', (tester) async {
      final api = FakeCatalogApi()..createdId = 'p-77';
      final results = await _pump(tester, permissions: _warehouse, api: api);
      await _tap(tester, find.text('abrir alta'));
      await _fillBasics(tester);
      await tester.enterText(find.byKey(const Key('variant-0-sku')), 'CLA-1');

      await _tap(tester, find.byKey(const Key('product-save')));

      expect(results.created, 'p-77');
      expect(api.created.single.toJson(), {
        'name': 'Clavos',
        'unitId': 'unit-pza',
        'variants': [
          {'sku': 'CLA-1'},
        ],
      });
    });

    testWidgets('con prices.update manda perfil y precio con 2 decimales', (
      tester,
    ) async {
      final api = FakeCatalogApi();
      final results = await _pump(tester, permissions: _admin, api: api);
      await _tap(tester, find.text('abrir alta'));
      await _fillBasics(tester);
      await tester.enterText(find.byKey(const Key('variant-0-price')), '25.5');

      await _tap(tester, find.byKey(const Key('product-save')));

      expect(results.created, 'p-new');
      final body = api.created.single.toJson();
      expect(body['taxProfile'], 'IVA_16');
      expect(body['variants'], [
        {'price': '25.50'},
      ]);
    });

    testWidgets('sku_taken con una variante va bajo el campo SKU', (
      tester,
    ) async {
      final api = FakeCatalogApi()
        ..actionError = const ApiError(statusCode: 409, errorCode: 'sku_taken');
      final results = await _pump(tester, permissions: _admin, api: api);
      await _tap(tester, find.text('abrir alta'));
      await _fillBasics(tester);
      await tester.enterText(find.byKey(const Key('variant-0-sku')), 'REF-600');

      await _tap(tester, find.byKey(const Key('product-save')));

      final message = AuthFailure.messages['sku_taken']!;
      expect(_under('variant-0-sku', message), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(results.created, isNull);
    });

    testWidgets('sku_taken con dos variantes: SnackBar y aviso solo en los SKU '
        'capturados', (tester) async {
      final api = FakeCatalogApi()
        ..actionError = const ApiError(statusCode: 409, errorCode: 'sku_taken');
      await _pump(tester, permissions: _admin, api: api);
      await _tap(tester, find.text('abrir alta'));
      await _fillBasics(tester);
      await _tap(tester, find.byKey(const Key('product-add-variant-draft')));
      await tester.enterText(find.byKey(const Key('variant-0-sku')), 'A-1');

      await _tap(tester, find.byKey(const Key('product-save')));

      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(AuthFailure.messages['sku_taken']!),
        ),
        findsOneWidget,
      );
      expect(_under('variant-0-sku', maybeTakenMessage), findsOneWidget);
      expect(_under('variant-1-sku', maybeTakenMessage), findsNothing);
      expect(api.created.single.variants, hasLength(2));
    });
  });

  group('edición', () {
    testWidgets('el Almacenista edita el nombre y no manda taxProfile', (
      tester,
    ) async {
      final api = FakeCatalogApi();
      final results = await _pump(tester, permissions: _warehouse, api: api);
      await _tap(tester, find.text('abrir edición'));

      await tester.enterText(
        find.byKey(const Key('product-name')),
        'Refresco 600 ml retornable',
      );
      await _tap(tester, find.byKey(const Key('product-save')));

      final (id, changes) = api.updates.single;
      expect(id, 'p-1');
      expect(changes.toJson(), {'name': 'Refresco 600 ml retornable'});
      expect(results.edited, isTrue);
    });

    testWidgets('sin cambios no llama a la API y cierra con false', (
      tester,
    ) async {
      final api = FakeCatalogApi();
      final results = await _pump(tester, permissions: _admin, api: api);
      await _tap(tester, find.text('abrir edición'));

      await _tap(tester, find.byKey(const Key('product-save')));

      expect(api.updates, isEmpty);
      expect(results.edited, isFalse);
    });

    testWidgets('cambiar el perfil con precios pide confirmación', (
      tester,
    ) async {
      final api = FakeCatalogApi();
      final results = await _pump(tester, permissions: _admin, api: api);
      await _tap(tester, find.text('abrir edición'));

      await _tap(tester, find.byKey(const Key('product-tax-profile')));
      await _tap(tester, find.text(TaxProfile.iva8.label).last);
      await _tap(tester, find.byKey(const Key('product-save')));

      expect(
        find.text(
          'Se recalculará el desglose de 1 precio; el precio final no cambia.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Cambiar perfil'));

      expect(api.updates.single.$2.toJson(), {'taxProfile': 'IVA_8'});
      expect(results.edited, isTrue);
    });
  });

  group('detalle', () {
    testWidgets('N3: el Almacenista agrega una variante sin campo de precio y '
        'la petición no lleva price', (tester) async {
      final api = FakeCatalogApi();
      await _pump(
        tester,
        permissions: _warehouse,
        api: api,
        initialLocation: '/products/p-1',
      );
      expect(find.text('Cambiar precio'), findsNothing);

      await _tap(tester, find.byKey(const Key('product-add-variant')));

      expect(find.byKey(const Key('variant-new-price')), findsNothing);
      expect(find.text(noPricePermissionMessage), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('variant-new-sku')),
        'REF-601',
      );
      await _tap(tester, find.byKey(const Key('variant-new-save')));

      final (productId, variant) = api.addedVariants.single;
      expect(productId, 'p-1');
      expect(variant.toJson(), {'sku': 'REF-601'});
      expect(find.text('Variante agregada'), findsOneWidget);
    });

    testWidgets('agregar variante con sku_taken muestra el error bajo el SKU', (
      tester,
    ) async {
      final api = FakeCatalogApi()
        ..actionError = const ApiError(statusCode: 409, errorCode: 'sku_taken');
      await _pump(
        tester,
        permissions: _admin,
        api: api,
        initialLocation: '/products/p-1',
      );

      await _tap(tester, find.byKey(const Key('product-add-variant')));
      expect(find.byKey(const Key('variant-new-price')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('variant-new-sku')),
        'REF-600',
      );
      await _tap(tester, find.byKey(const Key('variant-new-save')));

      expect(
        _under('variant-new-sku', AuthFailure.messages['sku_taken']!),
        findsOneWidget,
      );
    });
  });
}
