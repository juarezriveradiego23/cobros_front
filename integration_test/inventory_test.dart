// Inventario contra la API real de feature/inventario (Linux, AC 33). Necesita
// la API con el seed y los usuarios QA (`npm run db:seed` y
// `npm run db:seed:qa` en cobros_api): db:seed:qa deja DEMOB-SEM-1K con 15 en
// el almacén `principal` de demo-b a 72.0000. La URL y las credenciales van
// por --dart-define; nunca se usa el API_BASE_URL de config/dev.json:
//   QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
//   flutter test integration_test/inventory_test.dart -d linux \
//     --dart-define-from-file=config/dev.json \
//     --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
//     --dart-define=ORGANIZATION_CODE=demo-b \
//     --dart-define=E2E_USERNAME=qa-admin --dart-define=E2E_PIN=$QA_ADMIN_PIN
// Cada corrida aplica un ajuste de corrección de entrada de 1 a DEMOB-SEM-1K en
// `principal` (sin costo: usa el promedio), así que su existencia sube 1.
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

const _username = String.fromEnvironment(
  'E2E_USERNAME',
  defaultValue: 'qa-admin',
);
const _pin = String.fromEnvironment('E2E_PIN');

const _sku = 'DEMOB-SEM-1K';
const _warehouseCode = 'principal';
const _missingSample =
    'Falta la existencia de ejemplo: corre npm run db:seed:qa en cobros_api';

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

/// La ruta debe existir y exigir token: 401. Un 404 es una API sin inventario.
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
    final response = await dio.get<Object?>('/api/v1/inventory/stock');
    if (response.statusCode == 404) {
      fail(
        'La API en $url no tiene el módulo de inventario; usa '
        '--dart-define=API_BASE_URL con la API de feature/inventario',
      );
    }
    expect(
      response.statusCode,
      401,
      reason: 'GET $url/api/v1/inventory/stock sin token debe responder 401',
    );
  } on DioException catch (e) {
    fail('No se pudo conectar con la API en $url: ${e.message}');
  } finally {
    dio.close();
  }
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

  testWidgets('ajuste de corrección aplicado, existencia +1 y folio arriba '
      'en el kardex', (tester) async {
    if (_pin.isEmpty) {
      fail(
        'Falta --dart-define=E2E_PIN (PIN de $_username; QA_ADMIN_PIN en el '
        '.env de cobros_api)',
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
    final adjustments = find.byKey(const Key('home-adjustments'));
    final failed = find.textContaining('incorrectos');
    await _pumpUntil(
      tester,
      () => _present(adjustments) || _present(failed),
      waitingFor: 'el inicio con el botón Ajustes',
    );
    expect(failed, findsNothing, reason: 'la API rechazó las credenciales');

    // Precondición y existencia inicial, por la API con la sesión de la app.
    final before = await _sampleRow(container);
    if (before == null || before.averageCost == null) fail(_missingSample);
    final unit = before.unit;
    final expected = unit.format(before.onHand + Decimal.one);

    // Ajustes → Nuevo ajuste.
    await _tap(tester, adjustments);
    final newAdjustment = find.byKey(const Key('adjustments-new'));
    await _pumpUntil(
      tester,
      () => _present(newAdjustment) && !_loading(),
      waitingFor: 'la lista de ajustes',
    );
    await _tap(tester, newAdjustment);
    final warehouse = find.byKey(const Key('adjustment-warehouse'));
    await _pumpUntil(
      tester,
      () => _present(warehouse),
      waitingFor: 'el formulario de ajuste',
    );
    await _tap(tester, warehouse);
    await tester.pumpAndSettle();
    await _tap(tester, find.textContaining('($_warehouseCode)').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('adjustment-reason')));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Corrección').last);
    await tester.pumpAndSettle();

    // Partida: DEMOB-SEM-1K (Enter en la búsqueda la elige si es la única).
    await _tap(tester, find.byKey(const Key('adjustment-add-line')));
    final pickerSearch = find.byKey(const Key('picker-search'));
    await _pumpUntil(
      tester,
      () => _present(pickerSearch) && !_loading(),
      waitingFor: 'el buscador de variantes',
    );
    await tester.enterText(pickerSearch, _sku);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    final quantity = find.byKey(const Key('line-0-quantity'));
    final option = find.byKey(Key('picker-option-${before.variant.id}'));
    await _pumpUntil(
      tester,
      () => _present(quantity) || (_present(option) && !_loading()),
      waitingFor: 'la variante $_sku en el buscador',
    );
    if (!_present(quantity)) await _tap(tester, option);
    await tester.pumpAndSettle();
    await tester.enterText(quantity, '1');
    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const Key('line-0-direction')),
        matching: find.text('Entrada'),
      ),
    );
    await tester.pumpAndSettle();

    // Guardar → detalle del borrador → Aplicar → Confirmar.
    await _tap(tester, find.byKey(const Key('adjustment-save')));
    final folioText = find.byKey(const Key('adjustment-folio'));
    final apply = find.byKey(const Key('adjustment-apply'));
    await _pumpUntil(
      tester,
      () => _present(folioText) && _present(apply),
      waitingFor: 'el detalle del ajuste en borrador',
    );
    final folio = tester.widget<Text>(folioText).data!;
    await _tap(tester, apply);
    final confirm = find.byKey(const Key('operation-confirm'));
    await _pumpUntil(
      tester,
      () => _present(confirm),
      waitingFor: 'la confirmación de aplicar',
    );
    await _tap(tester, confirm);
    final applied = find.descendant(
      of: find.byKey(const Key('adjustment-status')),
      matching: find.text('Aplicado'),
    );
    final error = find.byKey(const Key('adjustment-error'));
    final lineError = find.byKey(const Key('adjustment-item-1-error'));
    await _pumpUntil(
      tester,
      () =>
          (_present(applied) && !_present(confirm)) ||
          _present(error) ||
          _present(lineError),
      waitingFor: 'el ajuste $folio aplicado',
    );
    expect(error, findsNothing, reason: 'la API rechazó aplicar el ajuste');
    expect(lineError, findsNothing, reason: 'la API rechazó la partida');
    expect(applied, findsOneWidget);

    // Atrás hasta el inicio → Existencias → buscar la variante.
    await _tap(tester, find.byType(BackButton));
    await _pumpUntil(
      tester,
      () => _present(newAdjustment) && !_loading(),
      waitingFor: 'la lista de ajustes',
    );
    await _tap(tester, find.byType(BackButton));
    final stockButton = find.byKey(const Key('home-stock'));
    await _pumpUntil(
      tester,
      () => _present(stockButton),
      waitingFor: 'el inicio',
    );
    await _tap(tester, stockButton);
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
    final quantities = tester.widget<Text>(
      find.byKey(Key('stock-quantities-${before.inventoryId}')),
    );
    expect(
      quantities.data,
      startsWith('Existencia $expected ·'),
      reason: 'la existencia debe subir 1 respecto de la inicial',
    );

    // Kardex: el folio del ajuste es el movimiento más reciente (arriba).
    await _tap(tester, row);
    final balance = find.byKey(const Key('kardex-balance'));
    await _pumpUntil(
      tester,
      () => _present(balance) && !_loading(),
      waitingFor: 'el kardex',
    );
    expect(
      tester.widget<Text>(balance).data,
      startsWith('Existencia $expected ·'),
    );
    final firstDocument = find
        .byWidgetPredicate(
          (w) =>
              w is TextButton &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('kardex-document-'),
        )
        .first;
    expect(
      find.descendant(of: firstDocument, matching: find.text(folio)),
      findsOneWidget,
      reason: 'el primer renglón del kardex debe ser el ajuste $folio',
    );
  });
}
