import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_movement_dialog.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

Future<(FakeSalesBackend, List<CashMovementView?>)> _open(
  WidgetTester tester,
  FakeResponse Function() onMovement,
) async {
  final backend = FakeSalesBackend();
  backend.adapter.on('POST', cashMovementsPath('s-1'), (_) => onMovement());
  final results = <CashMovementView?>[];
  final session = CashSessionView.fromJson(
    cashSessionJson(expectedCash: '350.00'),
  );
  await pumpCommerce(
    tester,
    backend: backend,
    permissions: const {'cash.movements'},
    home: DialogLauncher<CashMovementView?>(
      open: (context) => CashMovementDialog.show(
        context,
        session: session,
        type: CashMovementType.withdrawal,
      ),
      onResult: results.add,
    ),
  );
  await tester.tap(find.byKey(const Key('launch')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('movement-amount')), '400');
  await tester.enterText(
    find.byKey(const Key('movement-reason')),
    'Pago a proveedor',
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('movement-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('operation-confirm')));
  await tester.pumpAndSettle();
  return (backend, results);
}

/// Texto de error del campo de importe.
String? _amountError(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('movement-amount')))
    .decoration
    ?.errorText;

void main() {
  testWidgets('409 insufficient_cash muestra el mensaje del servidor junto al '
      'importe y el formulario sigue abierto', (tester) async {
    const server =
        'No hay suficiente efectivo en la caja; el esperado es 350.00';
    final (backend, results) = await _open(
      tester,
      () => FakeResponse(
        409,
        errorJson(
          409,
          'insufficient_cash',
          server,
          extra: {'expectedCash': '350.00'},
        ),
      ),
    );
    expect(_amountError(tester), server);
    expect(
      find.text('Ocurrió un error inesperado. Intenta de nuevo.'),
      findsNothing,
    );
    expect(find.byKey(const Key('movement-submit')), findsOneWidget);
    expect(results, isEmpty);
    expect(backend.adapter.last('POST', cashMovementsPath('s-1')).data, {
      'type': 'out',
      'amount': '400.00',
      'reason': 'Pago a proveedor',
    });
  });

  testWidgets('sin mensaje del servidor muestra el esperado de details', (
    tester,
  ) async {
    await _open(
      tester,
      () => const FakeResponse(409, {
        'statusCode': 409,
        'errorCode': 'insufficient_cash',
        'expectedCash': '350.00',
      }),
    );
    expect(
      _amountError(tester),
      r'El retiro es mayor que el efectivo esperado ($350.00).',
    );
    expect(find.byKey(const Key('movement-submit')), findsOneWidget);
  });

  testWidgets('con 201 cierra con el movimiento', (tester) async {
    final (_, results) = await _open(
      tester,
      () => FakeResponse(201, cashMovementJson(amount: '400.00')),
    );
    expect(find.byKey(const Key('movement-submit')), findsNothing);
    expect(results.single?.amount.toString(), '400');
  });
}
