// Punto de venta contra la API real de feature/pos-ventas-caja (Linux, criterio
// 34). Necesita la API con el seed y los usuarios QA (`npm run db:seed` y
// `npm run db:seed:qa` en cobros_api): la caja `caja-1` de demo-b, DEMOB-SEM-1K y
// DEMOB-CLA-KG con precio. Vende con qa-cajero; la limpieza previa (cerrar una
// sesión abierta en caja-1 o de qa-cajero) la hace qa-admin por HTTP. La URL y
// las credenciales van por --dart-define; nunca se usa el API_BASE_URL de
// config/dev.json:
//   QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
//   QA_CASHIER_PIN=$(grep '^QA_CASHIER_PIN=' ../cobros_api/.env | cut -d= -f2)
//   flutter test integration_test/pos_test.dart -d linux \
//     --dart-define-from-file=config/dev.json \
//     --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
//     --dart-define=ORGANIZATION_CODE=demo-b \
//     --dart-define=E2E_USERNAME=qa-cajero --dart-define=E2E_PIN=$QA_CASHIER_PIN \
//     --dart-define=E2E_ADMIN_PIN=$QA_ADMIN_PIN
// E2E_ADMIN_USERNAME es opcional (qa-admin por defecto). Cada corrida abre
// caja-1 con fondo 500.00, vende 1 DEMOB-SEM-1K y 0.500 DEMOB-CLA-KG con
// tarjeta + efectivo y cierra con el efectivo esperado (sin diferencia).
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'package:cobros_front/app/app.dart';
import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/pos/presentation/checkout_controller.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

const _username = String.fromEnvironment(
  'E2E_USERNAME',
  defaultValue: 'qa-cajero',
);
const _pin = String.fromEnvironment('E2E_PIN');
const _adminUsername = String.fromEnvironment(
  'E2E_ADMIN_USERNAME',
  defaultValue: 'qa-admin',
);
const _adminPin = String.fromEnvironment('E2E_ADMIN_PIN');
const _registerCode = 'caja-1';
const _piece = 'DEMOB-SEM-1K';
const _bulk = 'DEMOB-CLA-KG';
const _missingSample =
    'Falta la caja de ejemplo: corre npm run db:seed y npm run db:seed:qa en '
    'cobros_api';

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

bool _enabled(WidgetTester tester, Finder finder) {
  if (!_present(finder)) return false;
  final widget = tester.widget(finder);
  return widget is ButtonStyleButton && widget.onPressed != null;
}

Dio _http({String? token}) => Dio(
  BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 15),
    validateStatus: (_) => true,
    headers: {'Authorization': ?(token == null ? null : 'Bearer $token')},
  ),
);

/// La ruta debe existir y exigir token: 401. Un 404 es una API sin ventas.
Future<void> _checkApi() async {
  const url = AppConfig.apiBaseUrl;
  final dio = _http();
  try {
    final response = await dio.get<Object?>('/api/v1/sales');
    if (response.statusCode == 404) {
      fail(
        'La API en $url no tiene el módulo de ventas; usa '
        '--dart-define=API_BASE_URL con la API de feature/pos-ventas-caja',
      );
    }
    expect(
      response.statusCode,
      401,
      reason: 'GET $url/api/v1/sales sin token debe responder 401',
    );
  } on DioException catch (e) {
    fail('No se pudo conectar con la API en $url: ${e.message}');
  } finally {
    dio.close();
  }
}

/// Preparación (design §18.3): con [_adminUsername] cierra la sesión abierta
/// de `caja-1` (de cualquier cajero) y la de [cashierId] en otra caja, con
/// el efectivo esperado como contado. Devuelve el id de `caja-1`.
Future<String> _closeOpenSessions(String cashierId) async {
  final anonymous = _http();
  final String token;
  try {
    final login = await anonymous.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {
        'organizationCode': AppConfig.organizationCode,
        'username': _adminUsername,
        'pin': _adminPin,
      },
    );
    if (login.statusCode != 200 && login.statusCode != 201) {
      fail('El login de $_adminUsername respondió ${login.statusCode}');
    }
    token = login.data!['accessToken'] as String;
  } finally {
    anonymous.close();
  }
  final dio = _http(token: token);
  try {
    final registers = await dio.get<List<dynamic>>('/api/v1/cash-registers');
    final register = registers.data
        ?.cast<Map<String, dynamic>>()
        .where((r) => r['code'] == _registerCode)
        .firstOrNull;
    if (register == null) fail(_missingSample);
    final registerId = register['id'] as String;
    for (final query in [
      {'status': 'open', 'cashRegisterId': registerId},
      {'status': 'open', 'cashierId': cashierId},
    ]) {
      final page = await dio.get<Map<String, dynamic>>(
        '/api/v1/cash-sessions',
        queryParameters: query,
      );
      expect(page.statusCode, 200, reason: 'GET /cash-sessions $query');
      for (final s
          in (page.data!['items'] as List).cast<Map<String, dynamic>>()) {
        final closed = await dio.post<Map<String, dynamic>>(
          '/api/v1/cash-sessions/${s['id']}/close',
          data: {
            'countedCash': s['expectedCash'],
            'reason': 'limpieza de prueba',
          },
          options: Options(headers: {'Idempotency-Key': const Uuid().v4()}),
        );
        // 409 cash_session_closed: la cerró la consulta anterior.
        expect(
          closed.statusCode == 200 || closed.statusCode == 409,
          isTrue,
          reason: 'cerrar la sesión ${s['id']}: ${closed.statusCode}',
        );
      }
    }
    return registerId;
  } finally {
    dio.close();
  }
}

/// Exportador que guarda el PDF en memoria (sin diálogos del sistema).
class _RecordingExporter implements DocumentExporter {
  final List<Uint8List> saved = [];

  @override
  Future<ShareOutcome> share(Uint8List bytes, String filename) async {
    saved.add(bytes);
    return const ShareOutcome.shared();
  }

  @override
  Future<SaveOutcome> save(Uint8List bytes, String filename) async {
    saved.add(bytes);
    return const SaveOutcome.downloaded();
  }

  @override
  Future<bool> canPrint() async => false;

  @override
  Future<ActionOutcome> printPdf(Uint8List bytes, String name) async =>
      const ActionOutcome.cancelled();

  @override
  Future<ActionOutcome> openUrl(Uri uri) async => const ActionOutcome.done();
}

/// Busca [sku] con Enter y espera a que el carrito tenga [lines] partidas.
Future<void> _addBySku(WidgetTester tester, String sku, int lines) async {
  final search = find.byKey(const Key('pos-search'));
  await tester.enterText(search, sku);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  final line = find.byKey(Key('cart-line-${lines - 1}'));
  final message = find.byKey(const Key('pos-search-message'));
  await _pumpUntil(
    tester,
    () => _present(line) || _present(message),
    waitingFor: '$sku en el carrito',
  );
  if (_present(message)) {
    fail('No se pudo agregar $sku: ${tester.widget<Text>(message).data}');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('abre caja-1, vende tarjeta + efectivo, genera el ticket en PDF '
      'y cierra con el esperado', (tester) async {
    if (_pin.isEmpty || _adminPin.isEmpty) {
      fail(
        'Faltan --dart-define=E2E_PIN (PIN de $_username, QA_CASHIER_PIN) y '
        '--dart-define=E2E_ADMIN_PIN (PIN de $_adminUsername, QA_ADMIN_PIN) '
        'del .env de cobros_api',
      );
    }
    await _checkApi();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final exporter = _RecordingExporter();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        // En memoria: evita libsecret y no deja tokens en el equipo.
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        documentExporterProvider.overrideWithValue(exporter),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const CobrosApp()),
    );

    // Login con el cajero QA de la organización de --dart-define.
    await _pumpUntil(
      tester,
      () => _present(find.text('Iniciar sesión')),
      waitingFor: 'la pantalla de login',
    );
    await tester.enterText(find.byKey(const Key('login-username')), _username);
    for (final digit in _pin.split('')) {
      await _tap(tester, find.byKey(Key('pin-key-$digit')));
    }
    final cashButton = find.byKey(const Key('home-cash'));
    final failed = find.textContaining('incorrectos');
    await _pumpUntil(
      tester,
      () => _present(cashButton) || _present(failed),
      waitingFor: 'el inicio con el botón Caja',
    );
    expect(failed, findsNothing, reason: 'la API rechazó las credenciales');

    // Preparación por HTTP con el administrador.
    final cashierId = container.read(currentUserProvider)!.id;
    await _closeOpenSessions(cashierId);

    // Caja → abrir caja-1 con fondo 500.00.
    await _tap(tester, cashButton);
    final floatField = find.byKey(const Key('open-float'));
    await _pumpUntil(
      tester,
      () => _present(floatField),
      waitingFor: 'el formulario de abrir caja',
    );
    final registerDropdown = find.byKey(const Key('open-register'));
    final noRegisters = find.byKey(const Key('open-no-registers'));
    await _pumpUntil(
      tester,
      () => _present(registerDropdown) || _present(noRegisters),
      waitingFor: 'las cajas libres',
    );
    if (_present(noRegisters)) fail(_missingSample);
    await _tap(tester, registerDropdown);
    await tester.pumpAndSettle();
    final option = find.byKey(const Key('open-register-$_registerCode'));
    if (!_present(option)) fail('$_registerCode no está libre');
    await _tap(tester, option.last);
    await tester.pumpAndSettle();
    await tester.enterText(floatField, '500.00');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('open-session')));
    final confirm = find.byKey(const Key('operation-confirm'));
    await _pumpUntil(
      tester,
      () => _present(confirm),
      waitingFor: 'la confirmación de abrir caja',
    );
    await _tap(tester, confirm);
    final expected = find.byKey(const Key('cash-expected'));
    final openError = find.byKey(const Key('open-error'));
    await _pumpUntil(
      tester,
      () => _present(expected) || _present(openError),
      waitingFor: 'la sesión abierta',
    );
    expect(openError, findsNothing, reason: 'la API rechazó abrir la caja');
    expect(tester.widget<Text>(expected).data, r'Efectivo esperado $500.00');

    // Punto de venta: 1 DEMOB-SEM-1K y 0.500 DEMOB-CLA-KG.
    await _tap(tester, find.byKey(const Key('cash-pos')));
    await _pumpUntil(
      tester,
      () => _present(find.byKey(const Key('pos-search'))),
      waitingFor: 'el punto de venta',
    );
    await _addBySku(tester, _piece, 1);
    await _addBySku(tester, _bulk, 2);
    await _tap(tester, find.byKey(const Key('cart-line-1-quantity')));
    final quantityField = find.byKey(const Key('cart-quantity-field'));
    await _pumpUntil(
      tester,
      () => _present(quantityField),
      waitingFor: 'la cantidad de $_bulk',
    );
    await tester.enterText(quantityField, '0.500');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('cart-quantity-apply')));
    await tester.pumpAndSettle();
    expect(find.text('0.500 kg'), findsOneWidget);

    // Cobrar: tarjeta + efectivo (el efectivo cubre el resto exacto).
    final charge = find.byKey(const Key('pos-charge'));
    await _pumpUntil(
      tester,
      () => _enabled(tester, charge),
      waitingFor: 'el botón Cobrar habilitado',
    );
    // El aviso "Caja abierta" tapa el botón Cobrar mientras se ve.
    await _pumpUntil(
      tester,
      () => !_present(find.byType(SnackBar)),
      waitingFor: 'que se oculte el aviso de la caja',
    );
    await _tap(tester, charge);
    final total = find.byKey(const Key('checkout-total'));
    await _pumpUntil(
      tester,
      () => _present(total),
      waitingFor: 'la cotización del cobro',
    );
    final quote = container.read(checkoutControllerProvider).quote!;
    final card = quote.total > Decimal.fromInt(100)
        ? Decimal.fromInt(100)
        : Decimal.one;
    await _tap(tester, find.byKey(const Key('payment-add-card')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('payment-1-amount')),
      card.toStringAsFixed(2),
    );
    await tester.enterText(
      find.byKey(const Key('payment-1-reference')),
      'AUT-E2E-01',
    );
    await tester.pump();
    await _tap(tester, find.byKey(const Key('quick-cash-exact')));
    await tester.pumpAndSettle();
    final confirmCharge = find.byKey(const Key('checkout-confirm'));
    expect(_enabled(tester, confirmCharge), isTrue, reason: 'pagos válidos');
    await _tap(tester, confirmCharge);
    final folio = find.byKey(const Key('sale-done-folio'));
    final chargeError = find.byKey(const Key('checkout-error'));
    await _pumpUntil(
      tester,
      () => _present(folio) || _present(chargeError),
      waitingFor: 'la venta terminada',
    );
    expect(chargeError, findsNothing, reason: 'la API rechazó el cobro');
    expect(
      tester.widget<Text>(folio).data,
      matches(RegExp(r'^[A-Z0-9_-]+-\d{6,}$')),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('sale-done-total'))).data,
      'Total \$${quote.total.toStringAsFixed(2)}',
    );

    // Ticket en PDF: Descargar PDF entrega bytes que empiezan con %PDF.
    final save = find.byKey(const Key('ticket-save'));
    await _pumpUntil(
      tester,
      () => _enabled(tester, save),
      waitingFor: 'el PDF del ticket',
    );
    await _tap(tester, save);
    await tester.pumpAndSettle();
    expect(exporter.saved, isNotEmpty);
    expect(String.fromCharCodes(exporter.saved.last.take(4)), '%PDF');

    // Cerrar la caja con el efectivo esperado.
    container.read(appRouterProvider).go('/cash');
    final close = find.byKey(const Key('cash-close'));
    await _pumpUntil(
      tester,
      () => _present(close),
      waitingFor: 'la caja abierta',
    );
    final session = await container.read(currentCashSessionProvider.future);
    final expectedCash = session!.expectedCash;
    final cash = quote.total - card;
    expect(expectedCash, Decimal.fromInt(500) + cash);
    await _tap(tester, close);
    final counted = find.byKey(const Key('close-counted'));
    await _pumpUntil(
      tester,
      () => _present(counted),
      waitingFor: 'el cierre de caja',
    );
    await tester.enterText(counted, expectedCash.toStringAsFixed(2));
    await tester.pump();
    expect(find.text('Sin diferencia'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('close-submit')));
    await _pumpUntil(
      tester,
      () => _present(confirm),
      waitingFor: 'la confirmación del cierre',
    );
    await _tap(tester, confirm);
    final difference = find.byKey(const Key('report-difference'));
    await _pumpUntil(
      tester,
      () => _present(difference),
      waitingFor: 'el corte definitivo',
    );
    expect(tester.widget<Text>(difference).data, 'Sin diferencia');
    expect(
      container.read(appRouterProvider).state.uri.path,
      '/cash/sessions/${session.id}',
    );
  });
}
