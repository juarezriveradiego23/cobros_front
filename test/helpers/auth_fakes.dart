import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/app.dart';
import 'package:cobros_front/features/auth/data/auth_repository.dart';
import 'package:cobros_front/features/auth/data/organization_code_store.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/widgets/pin_dots.dart';

/// Repositorio de sesión falso: sin red ni almacenamiento.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.restoreUser});

  CurrentUser? restoreUser;
  Object? restoreError;

  /// Respuesta de login; si es `null`, el login falla con un error genérico.
  Future<CurrentUser> Function(String org, String username, String pin)?
  onLogin;
  Future<CurrentUser> Function(String currentPin, String newPin)? onChangePin;

  final List<(String, String, String)> loginCalls = [];
  final List<(String, String)> changePinCalls = [];
  int logoutCalls = 0;
  int clearLocalCalls = 0;

  @override
  Future<CurrentUser?> restore() async {
    final error = restoreError;
    if (error != null) throw error;
    return restoreUser;
  }

  @override
  Future<CurrentUser> login({
    required String organizationCode,
    required String username,
    required String pin,
  }) {
    loginCalls.add((organizationCode, username, pin));
    final handler = onLogin;
    if (handler == null) throw StateError('login no configurado');
    return handler(organizationCode, username, pin);
  }

  @override
  Future<CurrentUser> changePin({
    required String currentPin,
    required String newPin,
  }) {
    changePinCalls.add((currentPin, newPin));
    final handler = onChangePin;
    if (handler == null) throw StateError('changePin no configurado');
    return handler(currentPin, newPin);
  }

  @override
  Future<void> logout() async => logoutCalls++;

  @override
  Future<void> clearLocal() async => clearLocalCalls++;
}

class FakeOrganizationCodeStore implements OrganizationCodeStore {
  FakeOrganizationCodeStore([this.saved]);

  String? saved;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String code) async => saved = code;
}

/// Overrides de sesión para montar la app sin red ni Drift.
List<Override> authOverrides(
  FakeAuthRepository repository, {
  FakeOrganizationCodeStore? store,
}) => [
  authRepositoryProvider.overrideWithValue(repository),
  organizationCodeStoreProvider.overrideWithValue(
    store ?? FakeOrganizationCodeStore(),
  ),
];

/// Pantalla alta para que el PinPad completo quepa sin desplazar.
void useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Monta [CobrosApp] (router incluido) y espera a que se recupere la sesión.
Future<ProviderContainer> pumpCobrosApp(
  WidgetTester tester,
  List<Override> overrides, {
  bool settle = true,
}) async {
  useTallSurface(tester);
  final container = ProviderContainer(
    overrides: overrides,
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const CobrosApp()),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

/// Toca los dígitos de [pin] en el PinPad.
Future<void> tapPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.byKey(Key('pin-key-$digit')));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Dígitos capturados según los PinDots visibles.
int filledDots(WidgetTester tester) =>
    tester.widget<PinDots>(find.byType(PinDots)).filled;
