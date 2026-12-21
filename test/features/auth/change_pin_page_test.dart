import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';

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

  testWidgets('un PIN actual incorrecto vuelve al primer paso', (tester) async {
    repository.onChangePin = (_, _) async =>
        throw const ApiError(statusCode: 400, errorCode: 'invalid_current_pin');
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');
    await tapPin(tester, '135790');
    await tapPin(tester, '135790');

    expect(find.text('El PIN actual es incorrecto.'), findsOneWidget);
    expect(find.text('Escribe tu PIN actual'), findsOneWidget);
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

  testWidgets('Cerrar sesión vuelve al login', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();

    expect(repository.logoutCalls, 1);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });
}
