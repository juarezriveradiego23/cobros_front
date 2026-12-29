import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/sales_failure.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/routing_http_adapter.dart';

const _cancelButton = Key('sale-cancel');
const _confirm = Key('cancel-confirm');

Future<FakeSalesBackend> _open(
  WidgetTester tester, {
  bool sessionOpen = true,
  Set<String> permissions = const {'sales.read', 'sales.create'},
  FakeResponse Function(int call)? onCancel,
  FakeDocumentExporter? exporter,
  Map<String, dynamic>? detail,
}) async {
  final backend = FakeSalesBackend();
  var calls = 0;
  backend.adapter
    ..on(
      'GET',
      salePath('sale-1'),
      (_) =>
          FakeResponse(200, detail ?? saleDetailJson(sessionOpen: sessionOpen)),
    )
    ..on(
      'POST',
      saleCancelPath('sale-1'),
      (_) =>
          onCancel?.call(++calls) ??
          FakeResponse(200, saleDetailJson(status: 'cancelled')),
    );
  await pumpCommerceApp(
    tester,
    backend: backend,
    location: '/sales/sale-1',
    permissions: permissions,
    exporter: exporter,
  );
  return backend;
}

Future<void> _fillCancel(
  WidgetTester tester, {
  String? username,
  String? pin,
}) async {
  await tester.tap(find.byKey(_cancelButton));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('cancel-reason')),
    'El cliente devolvió el producto',
  );
  if (username != null) {
    await tester.enterText(
      find.byKey(const Key('cancel-supervisor-username')),
      username,
    );
  }
  if (pin != null) {
    await tester.enterText(find.byKey(const Key('cancel-supervisor-pin')), pin);
  }
  await tester.pump();
}

List<String?> _cancelKeys(FakeSalesBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.method == 'POST' && r.uri.path == saleCancelPath('sale-1'))
      r.headers['Idempotency-Key'] as String?,
];

bool _enabled(WidgetTester tester, Key key) =>
    tester.widget<TextField>(find.byKey(key)).enabled ?? true;

void main() {
  setUpAll(preloadTicketFonts);

  testWidgets('muestra partidas, pagos y totales; "Cancelar venta" solo con '
      'la sesión abierta', (tester) async {
    await _open(tester);
    expect(find.text('MATRIZ-000123'), findsWidgets);
    expect(find.text('Cobrado'), findsNWidgets(2));
    expect(find.byKey(_cancelButton), findsOneWidget);
    expect(find.byKey(const Key('ticket-share')), findsOneWidget);
  });

  testWidgets('sin sesión abierta no hay "Cancelar venta"', (tester) async {
    await _open(tester, sessionOpen: false);
    expect(find.byKey(_cancelButton), findsNothing);
  });

  testWidgets('sin sales.cancel pide supervisor; 403 deja el diálogo con el '
      'mensaje bajo el PIN y el segundo envío usa la misma clave', (
    tester,
  ) async {
    final backend = await _open(
      tester,
      onCancel: (call) => call == 1
          ? FakeResponse(
              403,
              errorJson(
                403,
                'invalid_supervisor_credentials',
                'Usuario o PIN del supervisor incorrectos',
              ),
            )
          : FakeResponse(200, saleDetailJson(status: 'cancelled')),
    );
    await _fillCancel(tester, username: 'gerente', pin: '111111');
    expect(find.text('Anula el cargo en la terminal'), findsOneWidget);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    final pinField = tester.widget<TextField>(
      find.byKey(const Key('cancel-supervisor-pin')),
    );
    expect(
      pinField.decoration?.errorText,
      'Usuario o PIN del supervisor incorrectos',
    );
    expect(fieldText(tester, const Key('cancel-supervisor-pin')), '');
    expect(
      fieldText(tester, const Key('cancel-reason')),
      'El cliente devolvió el producto',
    );
    expect(
      fieldText(tester, const Key('cancel-supervisor-username')),
      'gerente',
    );
    await tester.enterText(
      find.byKey(const Key('cancel-supervisor-pin')),
      '135790',
    );
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_cancelKeys(backend), ['key-1', 'key-1']);
    final body = backend.adapter.last('POST', saleCancelPath('sale-1')).data;
    expect(body, {
      'reason': 'El cliente devolvió el producto',
      'supervisor': {'username': 'gerente', 'pin': '135790'},
    });
    expect(find.text('Cancelada'), findsOneWidget);
  });

  testWidgets('con sales.cancel no pide supervisor', (tester) async {
    await _open(tester, permissions: const {'sales.read', 'sales.cancel'});
    await _fillCancel(tester);
    expect(find.byKey(const Key('cancel-supervisor-pin')), findsNothing);
    expect(buttonEnabled(tester, _confirm), isTrue);
  });

  testWidgets('409 sale_already_cancelled cierra el diálogo con un aviso', (
    tester,
  ) async {
    final backend = await _open(
      tester,
      permissions: const {'sales.read', 'sales.cancel'},
      onCancel: (_) => FakeResponse(
        409,
        errorJson(409, 'sale_already_cancelled', 'La venta ya está cancelada'),
      ),
    );
    final before = backend.adapter.count('GET', salePath('sale-1'));
    await _fillCancel(tester);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.byKey(_confirm), findsNothing);
    expect(find.text('La venta ya está cancelada.'), findsOneWidget);
    expect(backend.adapter.count('GET', salePath('sale-1')), before + 1);
  });

  testWidgets('un error de red deja el diálogo con "Reintentar" y la misma '
      'clave', (tester) async {
    final backend = await _open(
      tester,
      permissions: const {'sales.read', 'sales.cancel'},
      onCancel: (call) => call == 1
          ? const FakeResponse.networkError()
          : FakeResponse(200, saleDetailJson(status: 'cancelled')),
    );
    await _fillCancel(tester);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(_confirm),
        matching: find.text('Reintentar'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_cancelKeys(backend), ['key-1', 'key-1']);
  });

  testWidgets('tras un error de red el motivo y el supervisor quedan '
      'bloqueados y el reintento repite clave y motivo', (tester) async {
    final backend = await _open(
      tester,
      onCancel: (call) => call == 1
          ? const FakeResponse.networkError()
          : FakeResponse(200, saleDetailJson(status: 'cancelled')),
    );
    await _fillCancel(tester, username: 'gerente', pin: '135790');
    expect(find.byKey(const Key('cancel-retry-locked')), findsNothing);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_enabled(tester, const Key('cancel-reason')), isFalse);
    expect(_enabled(tester, const Key('cancel-supervisor-username')), isFalse);
    expect(_enabled(tester, const Key('cancel-supervisor-pin')), isFalse);
    expect(find.byKey(const Key('cancel-retry-locked')), findsOneWidget);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_cancelKeys(backend), ['key-1', 'key-1']);
    final bodies = [
      for (final r in backend.adapter.requests)
        if (r.method == 'POST') r.data,
    ];
    expect(bodies.first, bodies.last);
    expect(find.text('Cancelada'), findsOneWidget);
  });

  testWidgets('un PIN incorrecto en el reintento habilita de nuevo al '
      'supervisor; el motivo sigue bloqueado', (tester) async {
    final backend = await _open(
      tester,
      onCancel: (call) => switch (call) {
        1 => const FakeResponse.networkError(),
        2 => FakeResponse(
          403,
          errorJson(
            403,
            'invalid_supervisor_credentials',
            'Usuario o PIN del supervisor incorrectos',
          ),
        ),
        _ => FakeResponse(200, saleDetailJson(status: 'cancelled')),
      },
    );
    await _fillCancel(tester, username: 'gerente', pin: '111111');
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_enabled(tester, const Key('cancel-supervisor-pin')), isTrue);
    expect(_enabled(tester, const Key('cancel-supervisor-username')), isTrue);
    expect(fieldText(tester, const Key('cancel-supervisor-pin')), '');
    expect(_enabled(tester, const Key('cancel-reason')), isFalse);
    expect(find.byKey(const Key('cancel-retry-locked')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('cancel-supervisor-pin')),
      '135790',
    );
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_cancelKeys(backend), ['key-1', 'key-1', 'key-1']);
    expect(find.text('Cancelada'), findsOneWidget);
  });

  testWidgets('409 idempotency_key_reused con la venta ya cancelada cierra '
      'con éxito', (tester) async {
    final backend = await _open(
      tester,
      permissions: const {'sales.read', 'sales.cancel'},
      onCancel: (_) => FakeResponse(
        409,
        errorJson(409, 'idempotency_key_reused', 'Clave reutilizada'),
      ),
    );
    await _fillCancel(tester);
    backend.adapter.on(
      'GET',
      salePath('sale-1'),
      (_) => FakeResponse(200, saleDetailJson(status: 'cancelled')),
    );
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.byKey(_confirm), findsNothing);
    expect(find.text('Cancelada'), findsOneWidget);
    expect(find.text('Venta MATRIZ-000123 cancelada'), findsOneWidget);
    expect(
      find.text(SalesFailure.messages['idempotency_key_reused']!),
      findsNothing,
    );
  });

  testWidgets('409 idempotency_key_reused con la venta vigente avisa el '
      'error', (tester) async {
    await _open(
      tester,
      permissions: const {'sales.read', 'sales.cancel'},
      onCancel: (_) => FakeResponse(
        409,
        errorJson(409, 'idempotency_key_reused', 'Clave reutilizada'),
      ),
    );
    await _fillCancel(tester);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.byKey(_confirm), findsNothing);
    expect(
      find.text(SalesFailure.messages['idempotency_key_reused']!),
      findsOneWidget,
    );
    expect(find.text('Venta MATRIZ-000123 cancelada'), findsNothing);
  });

  testWidgets('con costos: costo resuelto o "Costo pendiente" por partida; '
      'sin la clave (sin inventory.read_costs) no hay costo', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('sale-line-cost-1')), findsNothing);
    expect(find.textContaining('Costo'), findsNothing);
    final lines = caseALinesJson(onHand: null);
    await tester.pumpWidget(const SizedBox());
    await _open(
      tester,
      detail: saleDetailJson(
        lines: [
          {...lines[0], 'unitCost': '12.0000', 'costStatus': 'resolved'},
          {...lines[1], 'unitCost': null, 'costStatus': 'pending'},
          {...lines[2], 'unitCost': '4.5000', 'costStatus': 'costed'},
        ],
      ),
    );
    String? cost(int line) =>
        tester.widget<Text>(find.byKey(Key('sale-line-cost-$line'))).data;
    expect(cost(1), r'Costo $12.0000 (resuelto)');
    expect(cost(2), 'Costo pendiente');
    expect(cost(3), r'Costo $4.5000');
  });

  testWidgets('venta cancelada: la partida sin costo no se marca como '
      '"Costo pendiente"', (tester) async {
    final lines = caseALinesJson(onHand: null);
    await _open(
      tester,
      detail: saleDetailJson(
        status: 'cancelled',
        lines: [
          {...lines[0], 'unitCost': null, 'costStatus': 'cancelled'},
          {...lines[1], 'unitCost': '4.5000', 'costStatus': 'costed'},
        ],
      ),
    );
    final cancelled = tester.widget<Text>(
      find.byKey(const Key('sale-line-cost-1')),
    );
    expect(cancelled.data, 'Sin costo (venta cancelada)');
    expect(cancelled.style, isNull);
    expect(find.text('Costo pendiente'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('sale-line-cost-2'))).data,
      r'Costo $4.5000',
    );
  });

  testWidgets('la venta cancelada muestra sus reembolsos con el estado y la '
      'referencia enmascarada', (tester) async {
    await _open(
      tester,
      detail: saleDetailJson(
        status: 'cancelled',
        refunds: [
          saleRefundJson(
            id: 'r-cash',
            paymentLine: 1,
            method: 'cash',
            amount: '52.40',
            status: 'completed',
          ),
          saleRefundJson(
            status: 'completed',
            completionMethod: 'transfer',
            completionReference: 'RASTREO 12345678',
          ),
          saleRefundJson(
            id: 'r-3',
            paymentLine: 3,
            status: 'rejected',
            rejectionReason: 'Cambio de producto',
          ),
        ],
      ),
    );
    expect(find.text('Reembolsos'), findsOneWidget);
    Finder inRefund(int line, String text) => find.descendant(
      of: find.byKey(Key('sale-refund-$line')),
      matching: find.text(text),
    );
    expect(inRefund(1, r'Efectivo $52.40'), findsOneWidget);
    expect(inRefund(1, 'Completado'), findsOneWidget);
    expect(
      inRefund(2, r'Transferencia $60.00 · devuelto por transferencia'),
      findsOneWidget,
    );
    expect(inRefund(2, 'Completado (•••5678)'), findsOneWidget);
    expect(inRefund(3, 'No procede'), findsOneWidget);
    expect(inRefund(3, 'No procede: Cambio de producto'), findsOneWidget);
    expect(find.textContaining('RASTREO'), findsNothing);
  });

  testWidgets('tras cancelar, Compartir entrega un PDF con "CANCELADA" y el '
      'motivo (antes, sin ella)', (tester) async {
    final exporter = FakeDocumentExporter();
    await _open(
      tester,
      permissions: const {'sales.read', 'sales.cancel'},
      exporter: exporter,
    );
    await tester.tap(find.byKey(const Key('ticket-share')));
    await tester.pumpAndSettle();
    expect(pdfText(exporter.shared.single.bytes), isNot(contains('CANCELADA')));

    await _fillCancel(tester);
    await tester.tap(find.byKey(_confirm));
    // Al llegar el detalle cancelado, los botones de PDF pasan por el
    // indicador de progreso mientras se regenera.
    var sawProgress = false;
    for (var i = 0; i < 50 && !sawProgress; i++) {
      await tester.pump(const Duration(milliseconds: 1));
      sawProgress =
          find.text('Cancelada').evaluate().isNotEmpty &&
          !buttonEnabled(tester, const Key('ticket-share')) &&
          find
              .descendant(
                of: find.byKey(const Key('ticket-share')),
                matching: find.byType(CircularProgressIndicator),
              )
              .evaluate()
              .isNotEmpty;
    }
    expect(sawProgress, isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ticket-share')));
    await tester.pumpAndSettle();
    final text = pdfText(exporter.shared.last.bytes);
    expect(text, contains('CANCELADA'));
    expect(text, contains('El cliente devolvió el producto'));
  });
}
