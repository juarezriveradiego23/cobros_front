// Login real contra la API (necesita cobros_api arrancada y el seed aplicado):
//   flutter test integration_test/auth_login_test.dart -d linux \
//     --dart-define-from-file=config/dev.json
// Credenciales: --dart-define=E2E_USERNAME=... --dart-define=E2E_PIN=...
// (por defecto admin / 246810, el SEED_ADMIN_PIN de .env.example).
// No cambia el PIN, así que se puede repetir.
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/app.dart';
import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

const _username = String.fromEnvironment('E2E_USERNAME', defaultValue: 'admin');
const _pin = String.fromEnvironment('E2E_PIN', defaultValue: '246810');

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('inicia sesión con el usuario del seed y cierra sesión', (
    tester,
  ) async {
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

    final login = find.text('Iniciar sesión');
    await _pumpUntil(
      tester,
      () => login.evaluate().isNotEmpty,
      waitingFor: 'la pantalla de login',
    );

    await tester.enterText(find.byKey(const Key('login-username')), _username);
    for (final digit in _pin.split('')) {
      await _tap(tester, find.byKey(Key('pin-key-$digit')));
    }

    // Según el estado del admin: cambio de PIN pendiente o inicio.
    final changePin = find.text('Cambiar PIN');
    final home = find.text('Inicio');
    final failed = find.textContaining('incorrectos');
    await _pumpUntil(
      tester,
      () =>
          changePin.evaluate().isNotEmpty ||
          home.evaluate().isNotEmpty ||
          failed.evaluate().isNotEmpty,
      waitingFor: 'la respuesta del login',
    );
    expect(failed, findsNothing, reason: 'la API rechazó las credenciales');
    expect(
      changePin.evaluate().isNotEmpty || home.evaluate().isNotEmpty,
      isTrue,
    );

    await _tap(tester, find.text('Cerrar sesión'));
    await _pumpUntil(
      tester,
      () => login.evaluate().isNotEmpty,
      waitingFor: 'volver al login tras cerrar sesión',
    );
  });
}
