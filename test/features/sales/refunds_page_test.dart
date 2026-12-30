import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/data/refunds_api.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart' show errorJson, pageJson;
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _confirm = Key('operation-confirm');

Future<FakeSalesBackend> _open(
  WidgetTester tester, {
  FakeResponse Function(Map<String, String> query)? onList,
}) async {
  final backend = FakeSalesBackend();
  backend.adapter.on('GET', RefundsApi.path, (options) {
    final query = options.uri.queryParameters;
    return onList?.call(query) ??
        FakeResponse(
          200,
          pageJson([
            if (query['status'] == 'pending') refundRowJson(),
            if (query['status'] == 'completed')
              refundRowJson(
                id: 'r-2',
                folio: 'MATRIZ-000125',
                status: 'completed',
                completionMethod: 'transfer',
                completionReference: 'RASTREO 12345678',
              ),
          ]),
        );
  });
  await pumpCommerceApp(
    tester,
    backend: backend,
    location: '/refunds',
    permissions: const {'payments.refund', 'sales.read'},
  );
  return backend;
}

List<Map<String, String>> _listQueries(FakeSalesBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.method == 'GET' && r.uri.path == RefundsApi.path)
      r.uri.queryParameters,
];

void main() {
  testWidgets('lista los pendientes con "Completar" y "No procede"; el filtro '
      'manda status y los completados no tienen botones', (tester) async {
    final backend = await _open(tester);
    expect(_listQueries(backend).single, {
      'status': 'pending',
      'page': '1',
      'pageSize': '20',
    });
    expect(find.textContaining(r'MATRIZ-000124 · $60.00'), findsOneWidget);
    expect(find.textContaining('Motivo: El cliente devolvió'), findsOneWidget);
    expect(find.byKey(const Key('refund-complete-r-1')), findsOneWidget);
    expect(find.byKey(const Key('refund-reject-r-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('refunds-status-completed')));
    await tester.pumpAndSettle();
    expect(_listQueries(backend).last['status'], 'completed');
    expect(find.textContaining('MATRIZ-000125'), findsOneWidget);
    expect(find.textContaining('Completado (•••5678)'), findsOneWidget);
    expect(find.byKey(const Key('refund-complete-r-2')), findsNothing);
    expect(find.byKey(const Key('refund-reject-r-2')), findsNothing);

    await tester.tap(find.byKey(const Key('refunds-status-rejected')));
    await tester.pumpAndSettle();
    expect(_listQueries(backend).last['status'], 'rejected');
    expect(find.text('No hay reembolsos'), findsOneWidget);
  });

  testWidgets('cada renglón muestra la referencia del pago original o "Sin '
      'referencia" (NIT 1)', (tester) async {
    await _open(
      tester,
      onList: (query) => FakeResponse(
        200,
        pageJson([
          refundRowJson(),
          refundRowJson(
            id: 'r-3',
            folio: 'MATRIZ-000126',
            paymentReference: null,
          ),
        ]),
      ),
    );
    final withReference = find.byKey(const Key('refund-row-r-1'));
    expect(
      find.descendant(
        of: withReference,
        matching: find.textContaining('Referencia del pago: SPEI 0042'),
      ),
      findsOneWidget,
    );
    final without = find.byKey(const Key('refund-row-r-3'));
    expect(
      find.descendant(
        of: without,
        matching: find.textContaining('Sin referencia'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: without,
        matching: find.textContaining('Referencia del pago'),
      ),
      findsNothing,
    );
  });

  testWidgets('completar manda forma, referencia e Idempotency-Key; avisa y '
      'recarga', (tester) async {
    final backend = await _open(tester);
    backend.adapter.on(
      'POST',
      refundCompletePath('r-1'),
      (_) => FakeResponse(
        200,
        refundRowJson(
          status: 'completed',
          completionMethod: 'transfer',
          completionReference: 'RASTREO 1234',
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('refund-complete-r-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('refund-reference')),
      ' RASTREO 1234 ',
    );
    await tester.enterText(
      find.byKey(const Key('refund-notes')),
      'A la cuenta de origen',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('refund-complete-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('(•••1234)'), findsOneWidget);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    final request = backend.adapter.last('POST', refundCompletePath('r-1'));
    expect(request.data, {
      'method': 'transfer',
      'reference': 'RASTREO 1234',
      'notes': 'A la cuenta de origen',
    });
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(find.text('Reembolso MATRIZ-000124: Completado'), findsOneWidget);
    expect(_listQueries(backend), hasLength(2));
  });

  testWidgets('"No procede" pide el motivo y lo manda', (tester) async {
    final backend = await _open(tester);
    backend.adapter.on(
      'POST',
      refundRejectPath('r-1'),
      (_) => FakeResponse(
        200,
        refundRowJson(status: 'rejected', rejectionReason: 'Cambio'),
      ),
    );
    await tester.tap(find.byKey(const Key('refund-reject-r-1')));
    await tester.pumpAndSettle();
    expect(buttonEnabled(tester, const Key('refund-reject-next')), isFalse);
    await tester.enterText(
      find.byKey(const Key('refund-reject-reason')),
      ' El cliente aceptó un cambio ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('refund-reject-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    final request = backend.adapter.last('POST', refundRejectPath('r-1'));
    expect(request.data, {'reason': 'El cliente aceptó un cambio'});
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(find.text('Reembolso MATRIZ-000124: No procede'), findsOneWidget);
  });

  testWidgets('409 invalid_refund_state avisa y recarga la lista', (
    tester,
  ) async {
    final backend = await _open(tester);
    backend.adapter.on(
      'POST',
      refundCompletePath('r-1'),
      (_) => FakeResponse(
        409,
        errorJson(409, 'invalid_refund_state', 'El reembolso ya no está'),
      ),
    );
    await tester.tap(find.byKey(const Key('refund-complete-r-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('refund-method-cash')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('refund-complete-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(backend.adapter.last('POST', refundCompletePath('r-1')).data, {
      'method': 'cash',
    });
    expect(
      find.text(SalesFailure.messages['invalid_refund_state']!),
      findsOneWidget,
    );
    expect(_listQueries(backend), hasLength(2));
  });
}
