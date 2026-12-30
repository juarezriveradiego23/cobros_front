import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';
import 'package:cobros_front/features/health/presentation/health_providers.dart';
import 'package:cobros_front/features/inventory/data/adjustments_api.dart';
import 'package:cobros_front/features/inventory/data/transfers_api.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

import '../helpers/auth_fakes.dart';
import '../helpers/auth_fixtures.dart';
import '../helpers/fake_catalog_api.dart';
import '../helpers/fake_inventory_api.dart';
import '../helpers/fake_users_api.dart';
import '../helpers/routing_http_adapter.dart';

class _FakeHealthApi implements HealthApi {
  @override
  Future<HealthStatus> fetch() async => const HealthStatus(
    overall: ApiOverall.ok,
    database: ComponentStatus.up,
    redis: ComponentStatus.up,
  );
}

/// Repositorio cuyo restore no termina hasta que la prueba lo decide.
class _SlowRestoreRepository extends FakeAuthRepository {
  final completer = Completer<CurrentUser?>();

  @override
  Future<CurrentUser?> restore() => completer.future;
}

void main() {
  final healthOverrides = [
    healthApiProvider.overrideWithValue(_FakeHealthApi()),
    localDbCheckProvider.overrideWith((ref) async => 0),
  ];

  String location(ProviderContainer c) =>
      c.read(appRouterProvider).state.uri.path;

  testWidgets('AC 16: mientras se recupera la sesión muestra /splash', (
    tester,
  ) async {
    final repository = _SlowRestoreRepository();
    final container = await pumpCobrosApp(
      tester,
      authOverrides(repository),
      settle: false,
    );
    expect(location(container), '/splash');
    expect(find.text('Cargando…'), findsOneWidget);

    repository.completer.complete(null);
    await tester.pumpAndSettle();
    expect(location(container), '/login');
  });

  testWidgets('AC 16: sin sesión cualquier ruta redirige a /login', (
    tester,
  ) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(FakeAuthRepository()),
      ...healthOverrides,
    ]);
    expect(location(container), '/login');

    for (final path in [
      '/',
      '/change-pin',
      '/users',
      '/users/new',
      '/users/x',
    ]) {
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(location(container), '/login', reason: path);
    }
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('sin sesión se puede abrir Estado del sistema', (tester) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(FakeAuthRepository()),
      ...healthOverrides,
    ]);

    await tester.tap(find.text('Estado del sistema'));
    await tester.pumpAndSettle();

    expect(location(container), '/status');
    expect(find.text('Estado del sistema'), findsOneWidget);
  });

  testWidgets('AC 16: con mustChangePin redirige a /change-pin', (
    tester,
  ) async {
    final container = await pumpCobrosApp(
      tester,
      authOverrides(
        FakeAuthRepository(
          restoreUser: testUser(
            mustChangePin: true,
            permissions: allUserPermissions,
          ),
        ),
      ),
    );
    expect(location(container), '/change-pin');

    for (final path in ['/', '/login', '/users']) {
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(location(container), '/change-pin', reason: path);
    }
  });

  testWidgets('con sesión, /login, /splash y /change-pin llevan al inicio', (
    tester,
  ) async {
    final container = await pumpCobrosApp(
      tester,
      authOverrides(FakeAuthRepository(restoreUser: testUser())),
    );
    expect(location(container), '/');

    for (final path in ['/login', '/splash', '/change-pin']) {
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(location(container), '/', reason: path);
    }
  });

  testWidgets('al expirar la sesión vuelve a /login con el aviso', (
    tester,
  ) async {
    final container = await pumpCobrosApp(
      tester,
      authOverrides(FakeAuthRepository(restoreUser: testUser())),
    );
    expect(find.text('Inicio'), findsOneWidget);

    container.read(authControllerProvider.notifier).sessionExpired();
    await tester.pumpAndSettle();

    expect(location(container), '/login');
    expect(
      find.text('Tu sesión expiró, inicia sesión de nuevo'),
      findsOneWidget,
    );
  });

  testWidgets('AC 16: sin users.read, /users lleva al inicio sin "Usuarios"', (
    tester,
  ) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(FakeAuthRepository(restoreUser: testUser())),
      usersApiProvider.overrideWithValue(FakeUsersApi()),
    ]);

    for (final path in ['/users', '/users/new', '/users/u-2']) {
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(location(container), '/', reason: path);
    }
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Usuarios'), findsNothing);
  });

  testWidgets('AC 16: sin users.create, /users/new lleva a /users', (
    tester,
  ) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(
        FakeAuthRepository(restoreUser: testUser(permissions: {'users.read'})),
      ),
      usersApiProvider.overrideWithValue(FakeUsersApi()),
    ]);

    container.read(appRouterProvider).go('/users/new');
    await tester.pumpAndSettle();
    expect(location(container), '/users');
    expect(find.text('Nuevo usuario'), findsNothing);

    container.read(appRouterProvider).go('/users/u-2');
    await tester.pumpAndSettle();
    expect(location(container), '/users/u-2');
    expect(find.text('Detalle del usuario'), findsOneWidget);
  });

  testWidgets('con users.read se navega del inicio a la lista', (tester) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(
        FakeAuthRepository(
          restoreUser: testUser(permissions: allUserPermissions),
        ),
      ),
      usersApiProvider.overrideWithValue(FakeUsersApi()),
    ]);

    await tester.tap(find.text('Usuarios'));
    await tester.pumpAndSettle();
    expect(location(container), '/users');
    expect(find.text('Nuevo usuario'), findsOneWidget);

    container.read(appRouterProvider).go('/users/new');
    await tester.pumpAndSettle();
    expect(location(container), '/users/new');
    expect(find.text('Crear usuario'), findsOneWidget);
  });

  group('AC 34: authRedirect del catálogo', () {
    String? redirect(Set<String> permissions, String location) => authRedirect(
      Authenticated(testUser(permissions: permissions)),
      location,
    );

    const catalogPaths = [
      '/products',
      '/products/new',
      '/products/x',
      '/products/x/edit',
    ];

    test('sin products.read todo /products lleva al inicio', () {
      for (final path in catalogPaths) {
        expect(redirect({}, path), '/', reason: path);
      }
    });

    test('solo con products.read: alta → lista y edición → detalle', () {
      const read = {'products.read'};
      expect(redirect(read, '/products'), isNull);
      expect(redirect(read, '/products/x'), isNull);
      expect(redirect(read, '/products/new'), '/products');
      expect(redirect(read, '/products/x/edit'), '/products/x');
    });

    test('con products.create y products.update pasan alta y edición', () {
      const all = {'products.read', 'products.create', 'products.update'};
      for (final path in catalogPaths) {
        expect(redirect(all, path), isNull, reason: path);
      }
    });

    test('/catalog/* exige su permiso de administración', () {
      const pages = {
        '/catalog/categories': 'categories.manage',
        '/catalog/brands': 'brands.manage',
        '/catalog/units': 'units.manage',
      };
      for (final MapEntry(key: path, value: permission) in pages.entries) {
        expect(redirect({'products.read'}, path), '/', reason: path);
        expect(redirect({permission}, path), isNull, reason: path);
      }
    });

    test('/scan solo exige sesión', () {
      expect(redirect({}, '/scan'), isNull);
      expect(authRedirect(const Unauthenticated(), '/scan'), '/login');
    });

    test('sin sesión /products y /catalog/* van a /login', () {
      for (final path in [...catalogPaths, '/catalog/units']) {
        expect(authRedirect(const Unauthenticated(), path), '/login');
      }
    });
  });

  group('AC 31: authRedirect del inventario (design §14.6)', () {
    String? redirect(Set<String> permissions, String location) => authRedirect(
      Authenticated(testUser(permissions: permissions)),
      location,
    );
    const read = {'inventory.read'};
    const readPaths = [
      '/inventory/stock',
      '/inventory/kardex/v-1/w-1',
      '/inventory/adjustments',
      '/inventory/adjustments/a-1',
      '/inventory/transfers',
      '/inventory/transfers/t-1',
    ];
    const adjustmentForms = [
      '/inventory/adjustments/new',
      '/inventory/adjustments/a-1/edit',
    ];
    const transferForms = [
      '/inventory/transfers/new',
      '/inventory/transfers/t-1/edit',
      '/inventory/transfers/t-1/receive',
    ];
    const allPaths = [
      ...readPaths,
      ...adjustmentForms,
      ...transferForms,
      '/inventory/warehouses',
    ];

    test('sin inventory.read todo /inventory lleva al inicio', () {
      const others = {
        'inventory.adjust',
        'inventory.transfer',
        'warehouses.manage',
        'products.read',
      };
      for (final path in allPaths) {
        expect(redirect({}, path), '/', reason: path);
        expect(redirect(others, path), '/', reason: path);
      }
    });

    test('con inventory.read pasan existencias, kardex, listas y detalles', () {
      for (final path in readPaths) {
        expect(redirect(read, path), isNull, reason: path);
      }
    });

    test('alta y edición de ajustes exigen inventory.adjust', () {
      for (final path in adjustmentForms) {
        expect(redirect(read, path), '/inventory/adjustments', reason: path);
        expect(
          redirect({...read, 'inventory.transfer'}, path),
          '/inventory/adjustments',
          reason: path,
        );
        expect(
          redirect({...read, 'inventory.adjust'}, path),
          isNull,
          reason: path,
        );
      }
    });

    test('alta, edición y recepción de transferencias exigen '
        'inventory.transfer', () {
      for (final path in transferForms) {
        expect(redirect(read, path), '/inventory/transfers', reason: path);
        expect(
          redirect({...read, 'inventory.adjust'}, path),
          '/inventory/transfers',
          reason: path,
        );
        expect(
          redirect({...read, 'inventory.transfer'}, path),
          isNull,
          reason: path,
        );
      }
    });

    test('/inventory/warehouses exige warehouses.manage', () {
      expect(redirect(read, '/inventory/warehouses'), '/');
      expect(
        redirect({
          ...read,
          'inventory.adjust',
          'inventory.transfer',
        }, '/inventory/warehouses'),
        '/',
      );
      expect(
        redirect({...read, 'warehouses.manage'}, '/inventory/warehouses'),
        isNull,
      );
    });

    test('sin sesión /inventory/* va a /login', () {
      for (final path in allPaths) {
        expect(
          authRedirect(const Unauthenticated(), path),
          '/login',
          reason: path,
        );
      }
    });
  });

  testWidgets('AC 31: el inicio muestra los accesos del inventario según '
      'los permisos', (tester) async {
    Future<void> pumpWith(Set<String> permissions) async {
      await pumpCobrosApp(
        tester,
        authOverrides(
          FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
        ),
      );
    }

    const labels = ['Existencias', 'Ajustes', 'Transferencias', 'Almacenes'];
    await pumpWith({});
    for (final label in labels) {
      expect(find.text(label), findsNothing, reason: label);
    }
    await pumpWith({'inventory.read'});
    for (final label in labels.take(3)) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Almacenes'), findsNothing);
    await pumpWith({'inventory.read', 'warehouses.manage'});
    expect(find.text('Almacenes'), findsOneWidget);
  });

  testWidgets('AC 31: con permisos se navega del inicio a existencias, '
      'ajustes, transferencias y almacenes; sin ellos vuelve', (tester) async {
    final backend = FakeInventoryBackend();
    backend.adapter
      ..on('GET', stockPath, (_) => FakeResponse(200, pageJson([])))
      ..on('GET', AdjustmentsApi.path, (_) => FakeResponse(200, pageJson([])))
      ..on('GET', TransfersApi.path, (_) => FakeResponse(200, pageJson([])));
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(
        FakeAuthRepository(
          restoreUser: testUser(
            permissions: {
              'inventory.read',
              'inventory.adjust',
              'inventory.transfer',
              'warehouses.manage',
            },
          ),
        ),
      ),
      usersApiProvider.overrideWithValue(FakeUsersApi()),
      ...backend.overrides,
    ]);
    final router = container.read(appRouterProvider);
    for (final (label, path, title) in [
      ('Existencias', '/inventory/stock', 'Existencias'),
      ('Ajustes', '/inventory/adjustments', 'Nuevo ajuste'),
      ('Transferencias', '/inventory/transfers', 'Nueva transferencia'),
      ('Almacenes', '/inventory/warehouses', 'Nuevo almacén'),
    ]) {
      router.go('/');
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(location(container), path, reason: label);
      expect(find.text(title), findsWidgets, reason: label);
    }
    for (final path in [
      '/inventory/adjustments/new',
      '/inventory/transfers/new',
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(location(container), path, reason: path);
    }
  });

  testWidgets('AC 34: sin products.read no hay accesos del catálogo y '
      '/products lleva al inicio', (tester) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(FakeAuthRepository(restoreUser: testUser())),
      catalogApiProvider.overrideWithValue(FakeCatalogApi()),
      taxonomyApiProvider.overrideWithValue(FakeTaxonomyApi()),
    ]);
    for (final label in ['Productos', 'Categorías', 'Marcas', 'Unidades']) {
      expect(find.text(label), findsNothing, reason: label);
    }

    for (final path in ['/products', '/products/new', '/catalog/units']) {
      container.read(appRouterProvider).go(path);
      await tester.pumpAndSettle();
      expect(location(container), '/', reason: path);
    }
  });

  testWidgets('AC 34: con permisos del catálogo se navega a la lista, al '
      'detalle, a la edición y a la administración', (tester) async {
    final container = await pumpCobrosApp(tester, [
      ...authOverrides(
        FakeAuthRepository(
          restoreUser: testUser(
            permissions: {
              'products.read',
              'products.create',
              'products.update',
              'categories.manage',
              'brands.manage',
              'units.manage',
            },
          ),
        ),
      ),
      catalogApiProvider.overrideWithValue(FakeCatalogApi()),
      taxonomyApiProvider.overrideWithValue(FakeTaxonomyApi()),
    ]);
    for (final label in ['Categorías', 'Marcas', 'Unidades']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await tester.tap(find.text('Productos'));
    await tester.pumpAndSettle();
    expect(location(container), '/products');
    expect(find.text('Refresco 600 ml'), findsOneWidget);

    await tester.tap(find.text('Refresco 600 ml'));
    await tester.pumpAndSettle();
    expect(location(container), '/products/p-1');
    expect(find.text('Detalle del producto'), findsOneWidget);

    container.read(appRouterProvider).go('/products/p-1/edit');
    await tester.pumpAndSettle();
    expect(location(container), '/products/p-1/edit');
    expect(find.text('Editar producto'), findsOneWidget);

    container.read(appRouterProvider).go('/products/new');
    await tester.pumpAndSettle();
    expect(find.text('Crear producto'), findsOneWidget);

    container.read(appRouterProvider).go('/catalog/units');
    await tester.pumpAndSettle();
    expect(location(container), '/catalog/units');
    expect(find.text('Kilogramo (kg)'), findsOneWidget);
  });

  group('authRedirect de venta y caja (design §16.5)', () {
    String? redirect(Set<String> permissions, String location) => authRedirect(
      Authenticated(testUser(permissions: permissions)),
      location,
    );
    const routes = {
      '/pos': 'sales.create',
      '/pos/done/sale-1': 'sales.create',
      '/cash': 'cash.open',
      '/cash/sessions': 'reports.cash',
      '/cash/sessions/s-1': 'reports.cash',
      '/cash/registers': 'cash_registers.manage',
      '/sales': 'sales.read',
      '/sales/sale-1': 'sales.read',
      '/payments/pending': 'payments.verify',
      '/refunds': 'payments.refund',
      '/settings/ticket': 'ticket_settings.manage',
    };

    test('cada ruta pasa con su permiso y sin él lleva al inicio', () {
      for (final MapEntry(key: path, value: permission) in routes.entries) {
        expect(redirect({permission}, path), isNull, reason: path);
        expect(redirect({}, path), '/', reason: path);
        final others = {
          for (final p in routes.values)
            if (p != permission) p,
        };
        if (path != '/cash/sessions/s-1') {
          expect(redirect(others, path), '/', reason: '$path sin $permission');
        }
      }
    });

    test('el corte admite cash.close; la lista de sesiones no', () {
      expect(redirect({'cash.close'}, '/cash/sessions/s-1'), isNull);
      expect(redirect({'cash.close'}, '/cash/sessions'), '/');
      expect(redirect({'reports.cash'}, '/cash/sessions/s-1'), isNull);
      expect(redirect({'cash.open'}, '/cash/sessions/s-1'), '/');
    });

    test('sin sesión todas van a /login', () {
      for (final path in routes.keys) {
        expect(
          authRedirect(const Unauthenticated(), path),
          '/login',
          reason: path,
        );
      }
    });
  });

  group('authRedirect de proveedores (design de compras §15.6)', () {
    String? redirect(Set<String> permissions, String location) => authRedirect(
      Authenticated(testUser(permissions: permissions)),
      location,
    );
    const read = {'suppliers.read'};

    test('sin suppliers.read todo /suppliers lleva al inicio', () {
      for (final path in ['/suppliers', '/suppliers/new', '/suppliers/s-1']) {
        expect(redirect({}, path), '/', reason: path);
        expect(redirect({'suppliers.manage'}, path), '/', reason: path);
      }
    });

    test('con suppliers.read pasan la lista y el proveedor; el alta exige '
        'suppliers.manage', () {
      expect(redirect(read, '/suppliers'), isNull);
      expect(redirect(read, '/suppliers/s-1'), isNull);
      expect(redirect(read, '/suppliers/new'), '/suppliers');
      expect(redirect({...read, 'suppliers.manage'}, '/suppliers/new'), isNull);
    });

    test('sin sesión van a /login', () {
      for (final path in ['/suppliers', '/suppliers/new', '/suppliers/s-1']) {
        expect(authRedirect(const Unauthenticated(), path), '/login');
      }
    });
  });

  group('authRedirect de compras (design de compras §15.6)', () {
    String? redirect(Set<String> permissions, String location) => authRedirect(
      Authenticated(testUser(permissions: permissions)),
      location,
    );
    const read = {'purchases.read'};
    const costs = {'inventory.read', 'inventory.read_costs'};
    const drafts = ['/purchases/new', '/purchases/po-1/edit'];

    test('sin purchases.read todo /purchases lleva al inicio', () {
      const others = {
        'purchases.create',
        'purchases.receive',
        'purchases.receive_direct',
        ...costs,
      };
      for (final path in ['/purchases', ...drafts, '/purchases/direct']) {
        expect(redirect({}, path), '/', reason: path);
        expect(redirect(others, path), '/', reason: path);
      }
    });

    test('con purchases.read pasan la lista y el detalle', () {
      expect(redirect(read, '/purchases'), isNull);
      expect(redirect(read, '/purchases/po-1'), isNull);
      expect(redirect({}, '/purchases/po-1'), '/');
      expect(redirect({}, '/purchases/po-1/receive'), '/');
    });

    test(
      'la recepción exige purchases.receive y si falta lleva al detalle',
      () {
        const path = '/purchases/po-1/receive';
        expect(redirect(read, path), '/purchases/po-1');
        expect(
          redirect({...read, 'purchases.create', ...costs}, path),
          '/purchases/po-1',
        );
        expect(redirect({...read, 'purchases.receive'}, path), isNull);
      },
    );

    test('sin sesión todo /purchases va a /login', () {
      for (final path in [
        '/purchases',
        '/purchases/new',
        '/purchases/direct',
        '/purchases/po-1',
        '/purchases/po-1/edit',
        '/purchases/po-1/receive',
      ]) {
        expect(
          authRedirect(const Unauthenticated(), path),
          '/login',
          reason: path,
        );
      }
    });

    test('alta y edición del borrador exigen purchases.create, '
        'inventory.read_costs e inventory.read', () {
      for (final path in drafts) {
        expect(redirect(read, path), '/purchases', reason: path);
        expect(
          redirect({...read, 'purchases.create', 'inventory.read'}, path),
          '/purchases',
          reason: '$path sin inventory.read_costs',
        );
        expect(
          redirect({...read, 'purchases.create', 'inventory.read_costs'}, path),
          '/purchases',
          reason: '$path sin inventory.read',
        );
        expect(
          redirect({...read, 'purchases.create', ...costs}, path),
          isNull,
          reason: path,
        );
      }
    });

    test('la recepción directa exige purchases.receive_direct con costos e '
        'inventario', () {
      const path = '/purchases/direct';
      expect(
        redirect({...read, 'purchases.create', ...costs}, path),
        '/purchases',
      );
      expect(
        redirect({...read, 'purchases.receive_direct', 'inventory.read'}, path),
        '/purchases',
      );
      expect(
        redirect({...read, 'purchases.receive_direct', ...costs}, path),
        isNull,
      );
    });
  });

  testWidgets('el botón "Compras" aparece solo con purchases.read', (
    tester,
  ) async {
    Future<void> pumpWith(Set<String> permissions) => pumpCobrosApp(
      tester,
      authOverrides(
        FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
      ),
    );
    await pumpWith({'purchases.create', 'suppliers.read'});
    expect(find.byKey(const Key('home-purchases')), findsNothing);
    await pumpWith({'purchases.read'});
    expect(find.byKey(const Key('home-purchases')), findsOneWidget);
    expect(find.byKey(const Key('home-suppliers')), findsNothing);
  });

  testWidgets('el botón "Proveedores" aparece solo con suppliers.read', (
    tester,
  ) async {
    Future<void> pumpWith(Set<String> permissions) => pumpCobrosApp(
      tester,
      authOverrides(
        FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
      ),
    );
    await pumpWith({'suppliers.manage', 'purchases.create'});
    expect(find.byKey(const Key('home-suppliers')), findsNothing);
    await pumpWith({'suppliers.read'});
    expect(find.byKey(const Key('home-suppliers')), findsOneWidget);
  });

  testWidgets('el inicio muestra los accesos de venta y caja según los '
      'permisos', (tester) async {
    const buttons = {
      'Punto de venta': 'sales.create',
      'Caja': 'cash.open',
      'Ventas': 'sales.read',
      'Transferencias por verificar': 'payments.verify',
      'Reembolsos': 'payments.refund',
      'Cortes': 'reports.cash',
      'Cajas': 'cash_registers.manage',
      'Datos del ticket': 'ticket_settings.manage',
    };
    Future<void> pumpWith(Set<String> permissions) => pumpCobrosApp(
      tester,
      authOverrides(
        FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
      ),
    );
    await pumpWith({});
    for (final label in buttons.keys) {
      expect(find.text(label), findsNothing, reason: label);
    }
    for (final MapEntry(key: label, value: permission) in buttons.entries) {
      await pumpWith({permission});
      expect(find.text(label), findsOneWidget, reason: label);
      for (final other in buttons.keys) {
        if (other != label) {
          expect(find.text(other), findsNothing, reason: '$label: $other');
        }
      }
    }
  });
}
