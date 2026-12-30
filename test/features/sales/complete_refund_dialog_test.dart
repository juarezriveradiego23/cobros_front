import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/presentation/complete_refund_dialog.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_sales_api.dart';

const _next = Key('refund-complete-next');

/// Abre el diálogo y devuelve una función que lee lo que devolvió al cerrar.
Future<RefundCompletion? Function()> _open(
  WidgetTester tester, {
  Map<String, dynamic>? refund,
}) async {
  RefundCompletion? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await CompleteRefundDialog.show(
              context,
              refund: RefundRow.fromJson(refund ?? refundRowJson()),
            );
          },
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  testWidgets('con transferencia la clave de rastreo es obligatoria', (
    tester,
  ) async {
    final result = await _open(tester);
    expect(find.text(r'Devolver $60.00'), findsOneWidget);
    expect(buttonEnabled(tester, _next), isFalse);
    await tester.enterText(find.byKey(const Key('refund-reference')), '   ');
    await tester.pump();
    expect(buttonEnabled(tester, _next), isFalse);
    await tester.enterText(
      find.byKey(const Key('refund-reference')),
      ' SPEI 77 ',
    );
    await tester.pump();
    expect(buttonEnabled(tester, _next), isTrue);
    await tester.tap(find.byKey(_next));
    await tester.pumpAndSettle();
    expect(result(), (
      method: RefundMethod.transfer,
      reference: 'SPEI 77',
      notes: null,
    ));
  });

  testWidgets('bajo "Devolver \$…" va la referencia del pago original o "Sin '
      'referencia" (NIT 1)', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('refund-payment-reference')), findsOneWidget);
    expect(find.text('Referencia del pago: SPEI 0042'), findsOneWidget);
    Navigator.of(tester.element(find.byType(CompleteRefundDialog))).pop();
    await tester.pumpAndSettle();

    await _open(tester, refund: refundRowJson(paymentReference: null));
    expect(find.text('Sin referencia'), findsOneWidget);
    expect(find.textContaining('Referencia del pago'), findsNothing);
  });

  testWidgets('con efectivo la referencia es opcional y avisa que no mueve '
      'la caja', (tester) async {
    final result = await _open(tester);
    await tester.tap(find.byKey(const Key('refund-method-cash')));
    await tester.pump();
    expect(find.textContaining('No mueve la caja'), findsOneWidget);
    expect(buttonEnabled(tester, _next), isTrue);
    await tester.tap(find.byKey(_next));
    await tester.pumpAndSettle();
    expect(result(), (method: RefundMethod.cash, reference: null, notes: null));
  });

  testWidgets('límites: referencia de 64 y nota de 500 caracteres', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byKey(const Key('refund-reference')), 'x' * 70);
    await tester.enterText(find.byKey(const Key('refund-notes')), 'n' * 510);
    await tester.pump();
    expect(fieldText(tester, const Key('refund-reference')).length, 64);
    expect(fieldText(tester, const Key('refund-notes')).length, 500);
    expect(buttonEnabled(tester, _next), isTrue);
  });
}
