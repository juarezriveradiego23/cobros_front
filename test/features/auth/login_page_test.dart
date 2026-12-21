import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/core/network/api_error.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';

final _username = find.byKey(const Key('login-username'));

void main() {
  late FakeAuthRepository repository;

  setUp(() {
    repository = FakeAuthRepository()
      ..onLogin = (_, _, _) async => testUser(permissions: {'users.read'});
  });

  testWidgets('el PinPad arma el PIN y envía al sexto dígito', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Organización: demo'), findsOneWidget);

    await tester.enterText(_username, ' Caja1 ');
    await tapPin(tester, '13579');
    expect(filledDots(tester), 5);
    expect(repository.loginCalls, isEmpty);

    await tapPin(tester, '0');

    expect(repository.loginCalls, [('demo', 'caja1', '135790')]);
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('borrar y limpiar quitan dígitos del PIN', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));
    await tester.enterText(_username, 'caja1');

    await tapPin(tester, '123');
    await tester.tap(find.byKey(const Key('pin-key-backspace')));
    await tester.pump();
    expect(filledDots(tester), 2);
    await tester.tap(find.byKey(const Key('pin-key-clear')));
    await tester.pump();
    expect(filledDots(tester), 0);
  });

  testWidgets('el teclado físico va al Usuario con foco y al PIN sin él', (
    tester,
  ) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    // Usuario tiene el foco al abrir: los dígitos no van al PIN.
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(filledDots(tester), 0);
    await tester.enterText(_username, 'caja1');
    await tester.pump();
    expect(filledDots(tester), 0);

    // Enter en Usuario pasa el foco al PIN.
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad4);
    await tester.pump();
    expect(filledDots(tester), 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(filledDots(tester), 1);
    expect(tester.widget<TextField>(_username).controller!.text, 'caja1');

    for (final key in [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit0,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.pumpAndSettle();
    expect(repository.loginCalls, [('demo', 'caja1', '246810')]);
  });

  testWidgets('un 401 muestra el mensaje y vacía el PIN', (tester) async {
    repository.onLogin = (_, _, _) async =>
        throw const ApiError(statusCode: 401, errorCode: 'invalid_credentials');
    await pumpCobrosApp(tester, authOverrides(repository));

    await tester.enterText(_username, 'caja1');
    await tapPin(tester, '111111');

    expect(find.text('Usuario o PIN incorrectos.'), findsOneWidget);
    expect(find.textContaining('bloquea'), findsNothing);
    expect(find.textContaining('intentos'), findsNothing);
    expect(filledDots(tester), 0);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('sin usuario no envía y lo pide', (tester) async {
    await pumpCobrosApp(tester, authOverrides(repository));

    await tapPin(tester, '246810');

    expect(repository.loginCalls, isEmpty);
    expect(find.text('Escribe tu usuario'), findsOneWidget);
  });

  testWidgets('Cambiar organización usa el código nuevo y lo guarda', (
    tester,
  ) async {
    final store = FakeOrganizationCodeStore();
    await pumpCobrosApp(tester, authOverrides(repository, store: store));

    await tester.tap(find.text('Cambiar'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar organización'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('organization-code')), 'x');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(
      find.text('De 3 a 32 letras minúsculas, números o guiones'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('organization-code')),
      'Demo-B',
    );
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Organización: demo-b'), findsOneWidget);

    await tester.enterText(_username, 'admin');
    await tapPin(tester, '135790');

    expect(repository.loginCalls.single.$1, 'demo-b');
    expect(store.saved, 'demo-b');
  });

  testWidgets('muestra el último código de organización guardado', (
    tester,
  ) async {
    await pumpCobrosApp(
      tester,
      authOverrides(repository, store: FakeOrganizationCodeStore('sucursal-2')),
    );

    expect(find.text('Organización: sucursal-2'), findsOneWidget);
  });
}
