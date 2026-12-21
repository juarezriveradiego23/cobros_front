import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/data/account_api.dart';
import 'package:cobros_front/features/auth/data/auth_repository.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';
import 'package:cobros_front/features/auth/data/token_refresher.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/routing_http_adapter.dart';

final _invalidCurrentPin = AuthFailure.messages['invalid_current_pin']!;
final _back = find.byKey(const Key('change-pin-back'));

void main() {
  late FakeAuthRepository repository;

  setUp(() {
    repository = FakeAuthRepository(
      restoreUser: testUser(mustChangePin: true, permissions: {'users.read'}),
    )..onChangePin = (_, _) async => testUser(permissions: {'users.read'});
  });

  testWidgets('rechaza un PIN nuevo débil como 123456', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));
    expect(find.text('Cambiar PIN'), findsOneWidget);
    expect(find.text('Escribe tu PIN actual'), findsOneWidget);

    await tapPin(tester, '246810');
    expect(find.text('Escribe tu PIN nuevo'), findsOneWidget);
    await tapPin(tester, '123456');

    expect(
      find.text(
        'El PIN no puede ser seis dígitos iguales ni una secuencia '
        'consecutiva',
      ),
      findsOneWidget,
    );
    expect(find.text('Escribe tu PIN nuevo'), findsOneWidget);
    expect(repository.changePinCalls, isEmpty);
  });

  testWidgets('avisa si la confirmación no coincide', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    expect(find.text('Confirma tu PIN nuevo'), findsOneWidget);
    await tapPin(tester, '135791');

    expect(
      find.text('Los PIN no coinciden. Escribe el PIN nuevo otra vez.'),
      findsOneWidget,
    );
    expect(find.text('Escribe tu PIN nuevo'), findsOneWidget);
    expect(repository.changePinCalls, isEmpty);
  });

  testWidgets('con éxito navega al inicio', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    await tapPin(tester, '135790');

    expect(repository.changePinCalls, [('246810', '135790')]);
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Cambiar PIN'), findsNothing);
  });

  testWidgets('muestra el paso actual y avanza de 1 a 3', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));
    expect(find.text('Paso 1 de 3'), findsOneWidget);

    await tapPin(tester, '246810');
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    await tapPin(tester, '135790');
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Confirma tu PIN nuevo'), findsOneWidget);
  });

  testWidgets('el paso 1 pide el PIN con el que se inició sesión', (
    tester,
  ) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    expect(find.text('Escribe tu PIN actual'), findsOneWidget);
    expect(
      find.text(
        'Es el PIN con el que acabas de iniciar sesión (el PIN temporal que '
        'te dio el administrador).',
      ),
      findsOneWidget,
    );
    expect(_back, findsNothing);
  });

  testWidgets('un PIN actual incorrecto vuelve al primer paso', (tester) async {
    repository.onChangePin = (_, _) async =>
        throw const ApiError(statusCode: 400, errorCode: 'invalid_current_pin');
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    await tapPin(tester, '135790');

    expect(
      _invalidCurrentPin,
      'El PIN actual no es correcto y el PIN nuevo no se guardó. Escribe el '
      'PIN con el que iniciaste sesión y después el PIN nuevo.',
    );
    expect(find.text(_invalidCurrentPin), findsOneWidget);
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Escribe tu PIN actual'), findsOneWidget);
    expect(filledDots(tester), 0);

    // El aviso sigue visible mientras vuelve a escribir el PIN actual.
    await tapPin(tester, '24');
    expect(find.text(_invalidCurrentPin), findsOneWidget);
    await tapPin(tester, '6810');
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(find.text(_invalidCurrentPin), findsNothing);
  });

  testWidgets('Atrás regresa del paso 3 al 2 y del 2 al 1', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '111111');
    await tapPin(tester, '135790');
    expect(find.text('Paso 3 de 3'), findsOneWidget);

    await tester.tap(_back);
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(find.text('Escribe tu PIN nuevo'), findsOneWidget);
    expect(filledDots(tester), 0);

    await tester.tap(_back);
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(find.text('Escribe tu PIN actual'), findsOneWidget);
    expect(_back, findsNothing);

    // El PIN actual mal capturado se corrige y el flujo sigue completo.
    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    await tapPin(tester, '135790');
    expect(repository.changePinCalls, [('246810', '135790')]);
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('account_locked cierra la sesión y muestra su mensaje', (
    tester,
  ) async {
    repository.onChangePin = (_, _) async =>
        throw const ApiError(statusCode: 403, errorCode: 'account_locked');
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    await tapPin(tester, '135790');

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text(AuthFailure.messages['account_locked']!), findsOneWidget);
    expect(repository.clearLocalCalls, 1);
  });

  testWidgets(
    'el 5.º PIN actual incorrecto (403 account_locked) cierra la sesión, '
    'borra el refresh y el login muestra el aviso',
    (tester) async {
      final adapter = RoutingHttpAdapter();
      final storage = InMemoryTokenStorage('rt-guardado');
      final tokens = AccessTokenHolder();
      adapter
        ..on(
          'POST',
          SessionApi.refreshPath,
          (_) => const FakeResponse(200, {
            'accessToken': 'access-1',
            'refreshToken': 'rt-rotado',
            'tokenType': 'Bearer',
            'expiresIn': 900,
          }),
        )
        ..on(
          'GET',
          AccountApi.mePath,
          (_) => FakeResponse(200, meJson(mustChangePin: true)),
        );
      var attempts = 0;
      adapter.on('POST', AccountApi.changePinPath, (_) {
        attempts++;
        return attempts < 5
            ? const FakeResponse(400, {
                'statusCode': 400,
                'message': 'El PIN actual es incorrecto',
                'errorCode': 'invalid_current_pin',
              })
            : const FakeResponse(403, {
                'statusCode': 403,
                'message':
                    'La cuenta está bloqueada temporalmente por intentos '
                    'fallidos',
                'errorCode': 'account_locked',
              });
      });
      final authDio = createAuthDio('http://api.test', ClientKind.native)
        ..httpClientAdapter = adapter;
      final dio = createDio('http://api.test')..httpClientAdapter = adapter;
      final sessionApi = SessionApi(authDio);
      final realRepository = AuthRepository(
        sessionApi: sessionApi,
        accountApi: AccountApi(dio, ClientKind.native),
        refresher: TokenRefresher(
          api: sessionApi,
          storage: storage,
          tokens: tokens,
          clientKind: ClientKind.native,
        ),
        storage: storage,
        tokens: tokens,
        clientKind: ClientKind.native,
      );
      await pumpCobrosApp(tester, [
        authRepositoryProvider.overrideWithValue(realRepository),
        organizationCodeStoreProvider.overrideWithValue(
          FakeOrganizationCodeStore(),
        ),
      ]);
      expect(find.text('Cambiar PIN'), findsOneWidget);
      expect(storage.refreshToken, 'rt-rotado');

      for (var i = 0; i < 4; i++) {
        await tapPin(tester, '246810');
        await tapPin(tester, '135790');
        await tapPin(tester, '135790');
        expect(find.text(_invalidCurrentPin), findsOneWidget);
        expect(find.text('Escribe tu PIN actual'), findsOneWidget);
      }
      expect(storage.refreshToken, 'rt-rotado');

      await tapPin(tester, '246810');
      await tapPin(tester, '135790');
      await tapPin(tester, '135790');

      expect(attempts, 5);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(
        find.text(AuthFailure.messages['account_locked']!),
        findsOneWidget,
      );
      expect(find.text(AuthFailure.sessionExpiredMessage), findsNothing);
      expect(storage.refreshToken, isNull);
      expect(tokens.token, isNull);
    },
  );

  testWidgets('Cerrar sesión vuelve al login', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();

    expect(repository.logoutCalls, 1);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });
}
