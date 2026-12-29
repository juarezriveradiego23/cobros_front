import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/data/cash_api.dart';
import 'package:cobros_front/features/cash/presentation/cash_page.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _openButton = Key('open-session');

Future<FakeSalesBackend> _pump(
  WidgetTester tester, {
  FakeResponse Function()? onOpen,
}) async {
  final backend = FakeSalesBackend()..withoutSession();
  backend.adapter
    ..on(
      'GET',
      CashApi.registersPath,
      (_) => FakeResponse(200, [
        cashRegisterJson(),
        cashRegisterJson(
          id: 'cr-2',
          code: 'caja-2',
          name: 'Caja 2',
          openSession: {
            'id': 's-9',
            'cashier': cashierJson(id: 'u-9', displayName: 'Otro'),
            'openedAt': cashDate,
          },
        ),
      ]),
    )
    ..on('GET', CashApi.sessionsPath, (_) => FakeResponse(200, pageJson([])))
    ..on(
      'POST',
      CashApi.sessionsPath,
      (_) => onOpen?.call() ?? FakeResponse(201, cashSessionJson()),
    );
  await pumpCommerce(
    tester,
    backend: backend,
    permissions: const {'cash.open', 'cash.close'},
    home: const CashPage(),
  );
  return backend;
}

Future<void> _openWith(WidgetTester tester, String amount) async {
  await tester.enterText(find.byKey(const Key('open-float')), amount);
  await tester.pump();
  await tester.tap(find.byKey(_openButton));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('operation-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('solo ofrece cajas libres; fondo "0" manda openingFloat "0.00"', (
    tester,
  ) async {
    final backend = await _pump(tester);
    expect(find.text('No tienes la caja abierta'), findsOneWidget);
    // Una sola caja libre: queda elegida.
    expect(find.text('Caja 1 · Matriz'), findsOneWidget);
    expect(find.text('Caja 2 · Matriz'), findsNothing);
    // Después de abrir, la sesión actual ya existe.
    backend.adapter.on(
      'GET',
      cashCurrentPath,
      (_) => FakeResponse(200, cashSessionJson()),
    );
    await _openWith(tester, '0');
    final request = backend.adapter.last('POST', CashApi.sessionsPath);
    expect(request.data, {'cashRegisterId': 'cr-1', 'openingFloat': '0.00'});
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(find.text('Caja abierta'), findsOneWidget);
    expect(find.byKey(const Key('cash-expected')), findsOneWidget);
  });

  testWidgets('fondo "1.234" deshabilita "Abrir caja" con la ayuda', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(find.byKey(const Key('open-float')), '1.234');
    await tester.pump();
    expect(buttonEnabled(tester, _openButton), isFalse);
    expect(find.text(moneyInputHint), findsOneWidget);
  });

  testWidgets('R4: 409 cash_session_already_open cierra el formulario, avisa '
      'y refresca la sesión', (tester) async {
    final backend = await _pump(
      tester,
      onOpen: () => FakeResponse(
        409,
        errorJson(
          409,
          'cash_session_already_open',
          'Ya tienes una sesión abierta',
        ),
      ),
    );
    final before = backend.adapter.count('GET', cashCurrentPath);
    backend.adapter.on(
      'GET',
      cashCurrentPath,
      (_) => FakeResponse(200, cashSessionJson()),
    );
    await _openWith(tester, '500');
    expect(
      find.text(SalesFailure.messages['cash_session_already_open']!),
      findsOneWidget,
    );
    expect(backend.adapter.count('GET', cashCurrentPath), before + 1);
    expect(find.byKey(const Key('open-float')), findsNothing);
    expect(find.byKey(const Key('cash-expected')), findsOneWidget);
  });

  testWidgets('409 cash_register_busy queda en el formulario junto a la caja', (
    tester,
  ) async {
    await _pump(
      tester,
      onOpen: () => FakeResponse(
        409,
        errorJson(409, 'cash_register_busy', 'La caja está ocupada'),
      ),
    );
    await _openWith(tester, '500');
    expect(
      find.text(SalesFailure.messages['cash_register_busy']!),
      findsOneWidget,
    );
    expect(find.byKey(const Key('open-float')), findsOneWidget);
  });
}
