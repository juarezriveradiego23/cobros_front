import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}) async {
  final backend = FakeSalesBackend();
  var calls = 0;
  backend.adapter
    ..on(
      'GET',
      salePath('sale-1'),
      (_) => FakeResponse(200, saleDetailJson(sessionOpen: sessionOpen)),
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
