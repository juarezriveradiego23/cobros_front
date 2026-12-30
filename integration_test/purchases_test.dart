// Compras contra la API real de feature/compras (Linux, design de compras
// §16.3). Necesita la API con el seed y los usuarios QA (`npm run db:seed` y
// `npm run db:seed:qa` en cobros_api): el proveedor "Ferretería Mayorista del
// Norte" de demo-b y DEMOB-PIN-BL en el almacén `principal` a 310.0000. La URL
// y las credenciales van por --dart-define; nunca se usa el API_BASE_URL de
// config/dev.json:
//   QA_WAREHOUSE_PIN=$(grep '^QA_WAREHOUSE_PIN=' ../cobros_api/.env | cut -d= -f2)
//   QA_GERENTE_PIN=$(grep '^QA_GERENTE_PIN=' ../cobros_api/.env | cut -d= -f2)
//   flutter test integration_test/purchases_test.dart -d linux \
//     --dart-define-from-file=config/dev.json \
//     --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
//     --dart-define=ORGANIZATION_CODE=demo-b \
//     --dart-define=E2E_WAREHOUSE_PIN=$QA_WAREHOUSE_PIN \
//     --dart-define=E2E_MANAGER_PIN=$QA_GERENTE_PIN
// E2E_WAREHOUSE_USERNAME (qa-almacen) y E2E_MANAGER_USERNAME (qa-gerente) son
// opcionales. Cada corrida crea una orden de 1 DEMOB-PIN-BL a 310.0000 en
// `principal` (no cambia el promedio de 310.0000), la autoriza con el gerente
// y la recibe completa con el almacenista, así que la existencia sube 1.
import 'package:decimal/decimal.dart';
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
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

const _warehouseUsername = String.fromEnvironment(
  'E2E_WAREHOUSE_USERNAME',
  defaultValue: 'qa-almacen',
);
// QA_WAREHOUSE_PIN del .env de cobros_api.
const _warehousePin = String.fromEnvironment('E2E_WAREHOUSE_PIN');
const _managerUsername = String.fromEnvironment(
  'E2E_MANAGER_USERNAME',
  defaultValue: 'qa-gerente',
);
// QA_GERENTE_PIN del .env de cobros_api.
const _managerPin = String.fromEnvironment('E2E_MANAGER_PIN');

const _sku = 'DEMOB-PIN-BL';
const _warehouseCode = 'principal';
const _supplierSearch = 'Mayorista del Norte';
const _missingSample =
    'Falta el ejemplo de compras: corre npm run db:seed y npm run db:seed:qa '
    'en cobros_api';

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

bool _loading() => _present(find.byType(CircularProgressIndicator));

/// Primer widget cuya clave empieza con [prefix].
Finder _firstKeyed(String prefix) => find
    .byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(prefix),
    )
    .first;

/// La ruta debe existir y exigir token: 401. Un 404 es una API sin compras.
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
    final response = await dio.get<Object?>('/api/v1/purchase-orders');
    if (response.statusCode == 404) {
      fail(
        'La API en $url no tiene el módulo de compras; usa '
        '--dart-define=API_BASE_URL con la API de feature/compras',
      );
    }
    expect(
      response.statusCode,
      401,
      reason: 'GET $url/api/v1/purchase-orders sin token debe responder 401',
    );
  } on DioException catch (e) {
    fail('No se pudo conectar con la API en $url: ${e.message}');
  } finally {
    dio.close();
  }
}

/// Login con [username] y [pin]; espera el inicio con "Compras".
Future<void> _login(WidgetTester tester, String username, String pin) async {
  await _pumpUntil(
    tester,
    () => _present(find.text('Iniciar sesión')),
    waitingFor: 'la pantalla de login',
  );
  await tester.enterText(find.byKey(const Key('login-username')), username);
  for (final digit in pin.split('')) {
    await _tap(tester, find.byKey(Key('pin-key-$digit')));
  }
  final purchases = find.byKey(const Key('home-purchases'));
  final failed = find.textContaining('incorrectos');
  await _pumpUntil(
    tester,
    () => _present(purchases) || _present(failed),
    waitingFor: 'el inicio de $username con el botón Compras',
  );
  expect(failed, findsNothing, reason: 'la API rechazó a $username');
}

/// Atrás hasta el inicio y "Cerrar sesión".
Future<void> _logout(WidgetTester tester) async {
  await _backToHome(tester);
  await _tap(tester, find.text('Cerrar sesión'));
  await _pumpUntil(
    tester,
    () => _present(find.text('Iniciar sesión')),
    waitingFor: 'la pantalla de login tras cerrar sesión',
  );
}

Future<void> _backToHome(WidgetTester tester) async {
  final home = find.byKey(const Key('home-purchases'));
  for (var i = 0; i < 6 && !_present(home); i++) {
    await _tap(tester, find.byType(BackButton).first);
    await tester.pumpAndSettle();
  }
  await _pumpUntil(tester, () => _present(home), waitingFor: 'el inicio');
}

/// Inicio → Compras → la orden [folio].
Future<void> _openOrder(WidgetTester tester, String folio) async {
  await _tap(tester, find.byKey(const Key('home-purchases')));
  final row = find.textContaining(folio);
  await _pumpUntil(
    tester,
    () => _present(row) && !_loading(),
    waitingFor: 'la orden $folio en la lista de compras',
  );
  await _tap(tester, row.first);
  await _pumpUntil(
    tester,
    () => _present(find.byKey(const Key('purchase-folio'))) && !_loading(),
    waitingFor: 'el detalle de $folio',
  );
}

Finder _status(String label) => find.descendant(
  of: find.byKey(const Key('purchase-status')),
  matching: find.text(label),
);

/// El detalle es un ListView perezoso: tras tocar un botón de abajo queda
/// desplazado y el folio y el estado ya no están construidos. Sube al inicio.
Future<void> _scrollDetailToTop(WidgetTester tester) async {
  final status = find.byKey(const Key('purchase-status'));
  if (_present(status)) return;
  await tester.scrollUntilVisible(
    status,
    -300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// Fila de [_sku] en [_warehouseCode], leída con la sesión de la app.
Future<StockRow?> _sampleRow(ProviderContainer container) async {
  final page = await container
      .read(inventoryApiProvider)
      .stock(search: _sku, pageSize: 100);
  for (final row in page.items) {
    if (row.variant.sku == _sku && row.warehouse.code == _warehouseCode) {
      return row;
    }
  }
  return null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('orden de 1 $_sku: el almacenista la crea, el gerente la '
      'autoriza y el almacenista la recibe; existencia +1 y kardex con la '
      'recepción', (tester) async {
    if (_warehousePin.isEmpty || _managerPin.isEmpty) {
      fail(
        'Faltan --dart-define=E2E_WAREHOUSE_PIN (PIN de $_warehouseUsername, '
        'QA_WAREHOUSE_PIN) y --dart-define=E2E_MANAGER_PIN (PIN de '
        '$_managerUsername, QA_GERENTE_PIN) del .env de cobros_api',
      );
    }
    await _checkApi();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        // En memoria: evita libsecret y no deja tokens en el equipo.
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const CobrosApp()),
    );

    // 1. El almacenista crea la orden.
    await _login(tester, _warehouseUsername, _warehousePin);
    final before = await _sampleRow(container);
    if (before == null) fail(_missingSample);
    final expected = before.unit.format(before.onHand + Decimal.one);

    await _tap(tester, find.byKey(const Key('home-purchases')));
    final newOrder = find.byKey(const Key('purchases-new'));
    await _pumpUntil(
      tester,
      () => _present(newOrder) && !_loading(),
      waitingFor: 'la lista de compras',
    );
    await _tap(tester, newOrder);
    final supplier = find.byKey(const Key('purchase-supplier'));
    await _pumpUntil(
      tester,
      () => _present(supplier),
      waitingFor: 'el formulario de la orden',
    );
    await _tap(tester, supplier);
    final supplierSearch = find.byKey(const Key('supplier-picker-search'));
    await _pumpUntil(
      tester,
      () => _present(supplierSearch) && !_loading(),
      waitingFor: 'el buscador de proveedores',
    );
    await tester.enterText(supplierSearch, _supplierSearch);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    final supplierOption = find.widgetWithText(ListTile, _supplierSearch);
    final noSuppliers = find.text('Sin resultados');
    await _pumpUntil(
      tester,
      () => _present(supplierOption) || _present(noSuppliers),
      waitingFor: 'el proveedor $_supplierSearch',
    );
    if (!_present(supplierOption)) fail(_missingSample);
    await _tap(tester, supplierOption.first);
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const Key('purchase-warehouse')));
    await tester.pumpAndSettle();
    await _tap(tester, find.textContaining('($_warehouseCode)').last);
    await tester.pumpAndSettle();

    // Partida: DEMOB-PIN-BL (Enter en la búsqueda la elige si es la única).
    await _tap(tester, find.byKey(const Key('purchase-add-line')));
    final pickerSearch = find.byKey(const Key('picker-search'));
    await _pumpUntil(
      tester,
      () => _present(pickerSearch) && !_loading(),
      waitingFor: 'el buscador de variantes',
    );
    await tester.enterText(pickerSearch, _sku);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    final quantity = find.byKey(const Key('purchase-line-0-quantity'));
    final option = find.byKey(Key('picker-option-${before.variant.id}'));
    await _pumpUntil(
      tester,
      () => _present(quantity) || (_present(option) && !_loading()),
      waitingFor: 'la variante $_sku en el buscador',
    );
    if (!_present(quantity)) await _tap(tester, option);
    await tester.pumpAndSettle();
    await tester.enterText(quantity, '1');
    await tester.enterText(
      find.byKey(const Key('purchase-line-0-cost')),
      '310.0000',
    );
    await tester.pumpAndSettle();
    expect(find.text('Total \$359.60'), findsOneWidget);

    // Guardar → la lista abre el detalle del borrador.
    await _tap(tester, find.byKey(const Key('purchase-save')));
    final folioText = find.byKey(const Key('purchase-folio'));
    final formError = find.byKey(const Key('purchase-form-error'));
    await _pumpUntil(
      tester,
      () =>
          (_present(folioText) && _present(_status('Borrador'))) ||
          _present(formError),
      waitingFor: 'el detalle de la orden en borrador',
    );
    expect(formError, findsNothing, reason: 'la API rechazó la orden');
    final folio = tester.widget<Text>(folioText).data!;
    expect(folio, startsWith('OC-'));
    await _logout(tester);

    // 2. El gerente la autoriza.
    await _login(tester, _managerUsername, _managerPin);
    await _openOrder(tester, folio);
    await _tap(tester, find.byKey(const Key('purchase-authorize')));
    final confirm = find.byKey(const Key('operation-confirm'));
    await _pumpUntil(
      tester,
      () => _present(confirm),
      waitingFor: 'la confirmación de autorizar',
    );
    await _tap(tester, confirm);
    final error = find.byKey(const Key('purchase-error'));
    await _pumpUntil(
      tester,
      () => !_present(confirm) || _present(error),
      waitingFor: 'el cierre de la confirmación de autorizar',
    );
    expect(error, findsNothing, reason: 'la API rechazó autorizar');
    await _scrollDetailToTop(tester);
    await _pumpUntil(
      tester,
      () => _present(_status('Autorizada')),
      waitingFor: 'la orden $folio autorizada',
    );
    await _logout(tester);

    // 3. El almacenista la recibe completa.
    await _login(tester, _warehouseUsername, _warehousePin);
    await _openOrder(tester, folio);
    await _tap(tester, find.byKey(const Key('purchase-receive')));
    final receive = find.byKey(const Key('receive-purchase-confirm'));
    await _pumpUntil(
      tester,
      () => _present(receive) && !_loading(),
      waitingFor: 'la pantalla de recepción',
    );
    expect(find.byKey(const Key('receive-partial-notice')), findsNothing);
    await _tap(tester, receive);
    await _pumpUntil(
      tester,
      () => _present(confirm),
      waitingFor: 'la confirmación de recibir',
    );
    await _tap(tester, confirm);
    final receiveError = find.byKey(const Key('receive-error'));
    final lineError = find.byKey(const Key('receive-1-error'));
    await _pumpUntil(
      tester,
      () =>
          (!_present(confirm) &&
              !_present(receive) &&
              _present(find.byKey(const Key('purchase-item-1')))) ||
          _present(receiveError) ||
          _present(lineError),
      waitingFor: 'el regreso al detalle de $folio',
    );
    expect(receiveError, findsNothing, reason: 'la API rechazó recibir');
    expect(lineError, findsNothing, reason: 'la API rechazó la partida');
    await _scrollDetailToTop(tester);
    await _pumpUntil(
      tester,
      () => _present(_status('Recibida')),
      waitingFor: 'la orden $folio recibida',
    );

    // 4. Existencias: +1; kardex: la recepción arriba con su folio RC-.
    await _backToHome(tester);
    await _tap(tester, find.byKey(const Key('home-stock')));
    final stockSearch = find.byKey(const Key('stock-search'));
    await _pumpUntil(
      tester,
      () => _present(stockSearch) && !_loading(),
      waitingFor: 'la lista de existencias',
    );
    await tester.enterText(stockSearch, _sku);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    final row = find.byKey(Key('stock-row-${before.inventoryId}'));
    await _pumpUntil(
      tester,
      () => _present(row) && !_loading(),
      waitingFor: 'la fila de $_sku en $_warehouseCode',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(Key('stock-quantities-${before.inventoryId}')),
          )
          .data,
      startsWith('Existencia $expected ·'),
      reason: 'la existencia debe subir 1 respecto de la inicial',
    );

    await _tap(tester, row);
    final balance = find.byKey(const Key('kardex-balance'));
    await _pumpUntil(
      tester,
      () => _present(balance) && !_loading(),
      waitingFor: 'el kardex',
    );
    final firstRow = _firstKeyed('kardex-row-');
    expect(
      find.descendant(of: firstRow, matching: find.text('Recepción de compra')),
      findsOneWidget,
      reason: 'el primer renglón del kardex debe ser la recepción',
    );
    expect(
      find.descendant(
        of: firstRow,
        matching: find.textContaining(RegExp('^RC-.* \\($folio\\)\$')),
      ),
      findsOneWidget,
      reason: 'el renglón debe mostrar el folio RC- de la recepción de $folio',
    );
  });
}
