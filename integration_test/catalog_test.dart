// Catálogo contra la API real de feature/catalogo (Linux, AC 36). Necesita la
// API con el seed y los usuarios QA (`npm run db:seed` y `npm run db:seed:qa`
// en cobros_api). La URL y las credenciales van por --dart-define; nunca se
// usa el API_BASE_URL de config/dev.json:
//   QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
//   flutter test integration_test/catalog_test.dart -d linux \
//     --dart-define-from-file=config/dev.json \
//     --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
//     --dart-define=ORGANIZATION_CODE=demo-b \
//     --dart-define=E2E_USERNAME=qa-admin --dart-define=E2E_PIN=$QA_ADMIN_PIN
// Crea un producto "Prueba integración <timestamp>" en demo-b cada vez.
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/app.dart';
import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

const _username = String.fromEnvironment(
  'E2E_USERNAME',
  defaultValue: 'qa-admin',
);
const _pin = String.fromEnvironment('E2E_PIN');

/// Espera con tiempo real (hay red de por medio) hasta que [done] se cumpla.
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  required String waitingFor,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Tiempo agotado esperando: $waitingFor');
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

bool _present(Finder finder) => finder.evaluate().isNotEmpty;

/// La ruta debe existir y exigir token: 401. Un 404 es una API sin catálogo.
Future<void> _checkApi() async {
  const url = AppConfig.apiBaseUrl;
  final dio = Dio(
    BaseOptions(
      baseUrl: url,
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      validateStatus: (_) => true,
    ),
  );
  try {
    final response = await dio.get<Object?>('/api/v1/products');
    if (response.statusCode == 404) {
      fail(
        'La API en $url no tiene el módulo de catálogo; usa '
        '--dart-define=API_BASE_URL con la API de feature/catalogo',
      );
    }
    expect(
      response.statusCode,
      401,
      reason: 'GET $url/api/v1/products sin token debe responder 401',
    );
  } on DioException catch (e) {
    fail('No se pudo conectar con la API en $url: ${e.message}');
  } finally {
    dio.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('alta de producto con precio, detalle, Atrás y búsqueda', (
    tester,
  ) async {
    if (_pin.isEmpty) {
      fail(
        'Falta --dart-define=E2E_PIN (PIN de $_username; QA_ADMIN_PIN en el '
        '.env de cobros_api)',
      );
    }
    await _checkApi();

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          // En memoria: evita libsecret y no deja tokens en el equipo.
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: const CobrosApp(),
      ),
    );

    // Login con el usuario QA de la organización de --dart-define.
    await _pumpUntil(
      tester,
      () => _present(find.text('Iniciar sesión')),
      waitingFor: 'la pantalla de login',
    );
    expect(
      find.text('Organización: ${AppConfig.organizationCode}'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('login-username')), _username);
    for (final digit in _pin.split('')) {
      await _tap(tester, find.byKey(Key('pin-key-$digit')));
    }
    final products = find.text('Productos');
    final failed = find.textContaining('incorrectos');
    await _pumpUntil(
      tester,
      () => _present(products) || _present(failed),
      waitingFor: 'el inicio con el botón Productos',
    );
    expect(failed, findsNothing, reason: 'la API rechazó las credenciales');

    // Lista.
    await _tap(tester, products);
    final search = find.byKey(const Key('products-search'));
    await _pumpUntil(
      tester,
      () =>
          _present(search) && !_present(find.byType(CircularProgressIndicator)),
      waitingFor: 'la lista de productos',
    );

    // Alta con precio 25.50 (IVA 16 %): base 21.98, IVA 3.52.
    final name = 'Prueba integración ${DateTime.now().millisecondsSinceEpoch}';
    await _tap(tester, find.text('Nuevo producto'));
    final unit = find.byKey(const Key('product-unit'));
    await _pumpUntil(
      tester,
      () => _present(unit),
      waitingFor: 'el formulario con las unidades',
    );
    await tester.enterText(find.byKey(const Key('product-name')), name);
    await _tap(tester, unit);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Pieza (pza)').last);
    await tester.pumpAndSettle();
    final price = find.byKey(const Key('variant-0-price'));
    await tester.ensureVisible(price);
    await tester.enterText(price, '25.50');
    await tester.pumpAndSettle();
    expect(find.text(r'Base $21.98'), findsOneWidget);
    expect(find.text(r'IVA 16 % $3.52'), findsOneWidget);
    expect(find.text(r'Total $25.50'), findsOneWidget);

    // Guardar → detalle del producto nuevo.
    await _tap(tester, find.byKey(const Key('product-save')));
    final detailName = find.byKey(const Key('product-detail-name'));
    await _pumpUntil(
      tester,
      () => _present(detailName),
      waitingFor: 'el detalle del producto nuevo',
    );
    expect(tester.widget<Text>(detailName).data, name);
    // La tarjeta de la variante puede quedar fuera de la ventana (ListView
    // perezosa): se desplaza hasta ella antes de buscar el total.
    final total = find.text(r'Total $25.50');
    await tester.scrollUntilVisible(
      total,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(total, findsOneWidget);

    // Atrás → la lista se recarga con el producto nuevo.
    await _tap(tester, find.byType(BackButton));
    final row = find.descendant(
      of: find.byType(ListTile),
      matching: find.text(name),
    );
    final loadMore = find.byKey(const Key('products-load-more'));
    await _pumpUntil(
      tester,
      () =>
          _present(search) && !_present(find.byType(CircularProgressIndicator)),
      waitingFor: 'la lista recargada',
    );
    // La lista es perezosa: con muchos productos la fila nueva (o "Cargar
    // más") puede quedar fuera de la ventana; se desplaza hasta verla.
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    for (var i = 0; i < 50 && !_present(row) && !_present(loadMore); i++) {
      await tester.drag(list, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    expect(
      _present(row) || _present(loadMore),
      isTrue,
      reason: 'la lista recargada no muestra el producto nuevo',
    );

    // Buscar y encontrarlo.
    await tester.enterText(search, name);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _pumpUntil(
      tester,
      () => _present(row) && !_present(loadMore),
      waitingFor: 'el producto en la búsqueda',
    );
    expect(row, findsOneWidget);
  });
}
