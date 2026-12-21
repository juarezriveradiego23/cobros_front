import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';
import 'package:cobros_front/features/health/presentation/health_providers.dart';

import '../helpers/auth_fakes.dart';
import '../helpers/auth_fixtures.dart';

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

    for (final path in ['/', '/change-pin']) {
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

    for (final path in ['/', '/login']) {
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
}
