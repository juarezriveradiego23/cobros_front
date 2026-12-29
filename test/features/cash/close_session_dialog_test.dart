import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/close_session_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _submit = Key('close-submit');

Future<(FakeSalesBackend, List<OperationOutcome<CashSessionView>>)> _open(
  WidgetTester tester, {
  String expectedCash = '600.00',
  FakeResponse Function()? onClose,
}) async {
  final backend = FakeSalesBackend();
  backend.adapter.on(
    'POST',
    cashClosePath('s-1'),
    (_) =>
        onClose?.call() ??
        FakeResponse(
          200,
          cashSessionJson(status: 'closed', expectedCash: expectedCash),
        ),
  );
  final outcomes = <OperationOutcome<CashSessionView>>[];
  final session = CashSessionView.fromJson(
    cashSessionJson(expectedCash: expectedCash),
  );
  await pumpCommerce(
    tester,
    backend: backend,
    permissions: const {'cash.close'},
    home: DialogLauncher<OperationOutcome<CashSessionView>>(
      open: (context) => CloseSessionDialog.show(context, session: session),
      onResult: outcomes.add,
    ),
  );
  await tester.tap(find.byKey(const Key('launch')));
  await tester.pumpAndSettle();
  return (backend, outcomes);
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(_submit));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('operation-confirm')));
  await tester.pumpAndSettle();
}

Map<String, dynamic> _closeBody(FakeSalesBackend backend) =>
    backend.adapter.last('POST', cashClosePath('s-1')).data
        as Map<String, dynamic>;

void main() {
  testWidgets('muestra "Faltante \$10.00" antes de confirmar', (tester) async {
    await _open(tester);
    expect(find.text(r'Efectivo esperado: $600.00'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('close-counted')), '590');
    await tester.pump();
    expect(find.text(r'Faltante $10.00'), findsOneWidget);
    await tester.tap(find.byKey(_submit));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'(Faltante $10.00)'), findsOneWidget);
  });

  testWidgets('contado "0" con esperado 350.00: faltante, botón habilitado y '
      'countedCash "0.00"', (tester) async {
    final (backend, _) = await _open(tester, expectedCash: '350.00');
    await tester.enterText(find.byKey(const Key('close-counted')), '0');
    await tester.pump();
    expect(find.text(r'Faltante $350.00'), findsOneWidget);
    expect(buttonEnabled(tester, _submit), isTrue);
    await _confirm(tester);
    expect(_closeBody(backend)['countedCash'], '0.00');
  });

  testWidgets('contado "-1" deshabilita el botón', (tester) async {
    await _open(tester);
    await tester.enterText(find.byKey(const Key('close-counted')), '-1');
    await tester.pump();
    expect(buttonEnabled(tester, _submit), isFalse);
    expect(
      find.text('Usa punto decimal y hasta 2 decimales, p. ej. 99.90'),
      findsOneWidget,
    );
  });

  testWidgets('R1: la nota vacía tras trim no se manda; con texto va '
      'recortada', (tester) async {
    final (backend, _) = await _open(tester);
    await tester.enterText(find.byKey(const Key('close-counted')), '600');
    await tester.enterText(find.byKey(const Key('close-notes')), '   ');
    await tester.pump();
    await _confirm(tester);
    expect(_closeBody(backend), {'countedCash': '600.00'});

    await tester.tap(find.byKey(const Key('launch')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('close-counted')), '600');
    await tester.enterText(
      find.byKey(const Key('close-notes')),
      '  Todo bien ',
    );
    await tester.pump();
    await _confirm(tester);
    expect(_closeBody(backend), {
      'countedCash': '600.00',
      'notes': 'Todo bien',
    });
  });

  testWidgets('409 cash_session_closed muestra su mensaje (no el genérico) y '
      'cierra', (tester) async {
    final (_, outcomes) = await _open(
      tester,
      onClose: () => FakeResponse(
        409,
        errorJson(409, 'cash_session_closed', 'La sesión ya está cerrada'),
      ),
    );
    await tester.enterText(find.byKey(const Key('close-counted')), '600');
    await tester.pump();
    await _confirm(tester);
    expect(
      find.text(SalesFailure.messages['cash_session_closed']!),
      findsOneWidget,
    );
    expect(find.text('Ocurrió un error inesperado'), findsNothing);
    expect(find.byKey(_submit), findsNothing);
    expect(outcomes.single, isA<OperationFailed<CashSessionView>>());
  });

  testWidgets('con 200 devuelve OperationSucceeded con la sesión cerrada', (
    tester,
  ) async {
    final (backend, outcomes) = await _open(tester);
    await tester.enterText(find.byKey(const Key('close-counted')), '590');
    await tester.pump();
    await _confirm(tester);
    final outcome = outcomes.single;
    expect(outcome, isA<OperationSucceeded<CashSessionView>>());
    final session = (outcome as OperationSucceeded<CashSessionView>).result;
    expect(session.status, CashSessionStatus.closed);
    expect(
      backend.adapter
          .last('POST', cashClosePath('s-1'))
          .headers['Idempotency-Key'],
      'key-1',
    );
  });
}
