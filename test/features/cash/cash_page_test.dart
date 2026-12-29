import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/cash/data/cash_api.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _cashier = {'cash.open', 'cash.close', 'cash.movements'};

Future<ProviderContainer> _openCash(
  WidgetTester tester,
  FakeSalesBackend backend,
) async {
  backend.adapter
    ..on(
      'GET',
      CashApi.registersPath,
      (_) => FakeResponse(200, [cashRegisterJson()]),
    )
    ..on(
      'GET',
      cashReportPath('s-1'),
      (_) => FakeResponse(200, cashReportJson()),
    );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: _cashier)),
    ),
    ...backend.overrides,
    documentExporterProvider.overrideWithValue(FakeDocumentExporter()),
    pdfCompressionProvider.overrideWithValue(false),
  ]);
  container.read(appRouterProvider).go('/cash');
  await tester.pumpAndSettle();
  return container;
}

String _location(ProviderContainer c) =>
    c.read(appRouterProvider).state.uri.path;

void main() {
  setUpAll(preloadTicketFonts);

  testWidgets('sin sesión muestra "Último corte" con la diferencia y "Ver '
      'corte" abre /cash/sessions/<id>', (tester) async {
    final backend = FakeSalesBackend()..withoutSession();
    backend.adapter.on(
      'GET',
      CashApi.sessionsPath,
      (_) => FakeResponse(200, pageJson([cashSessionJson(status: 'closed')])),
    );
    final container = await _openCash(tester, backend);
    expect(find.byKey(const Key('cash-last-closed')), findsOneWidget);
    expect(find.text(r'Faltante $10.00'), findsOneWidget);
    expect(find.byKey(const Key('open-float')), findsOneWidget);
    final query = backend.adapter
        .last('GET', CashApi.sessionsPath)
        .uri
        .queryParameters;
    expect(query, {
      'status': 'closed',
      'cashierId': 'u-1',
      'page': '1',
      'pageSize': '1',
    });
    await tester.tap(find.byKey(const Key('cash-last-report')));
    await tester.pumpAndSettle();
    expect(_location(container), '/cash/sessions/s-1');
    expect(find.text('Corte de caja'), findsOneWidget);
  });

  testWidgets('sin sesiones cerradas no hay tarjeta y se puede abrir caja', (
    tester,
  ) async {
    final backend = FakeSalesBackend()..withoutSession();
    backend.adapter.on(
      'GET',
      CashApi.sessionsPath,
      (_) => FakeResponse(200, pageJson([])),
    );
    await _openCash(tester, backend);
    expect(find.byKey(const Key('cash-last-closed')), findsNothing);
    expect(find.byKey(const Key('open-float')), findsOneWidget);
  });

  testWidgets('si la consulta del último corte falla, no hay tarjeta y se '
      'puede abrir caja', (tester) async {
    final backend = FakeSalesBackend()..withoutSession();
    backend.adapter.on(
      'GET',
      CashApi.sessionsPath,
      (_) => FakeResponse(500, errorJson(500, 'internal', 'Error')),
    );
    await _openCash(tester, backend);
    expect(find.byKey(const Key('cash-last-closed')), findsNothing);
    expect(find.byKey(const Key('open-float')), findsOneWidget);
  });

  testWidgets('con sesión abierta, cerrar muestra "Caja cerrada" y lleva al '
      'corte de la sesión', (tester) async {
    final backend = FakeSalesBackend();
    backend.adapter.on('POST', cashClosePath('s-1'), (_) {
      backend.withoutSession();
      return FakeResponse(200, cashSessionJson(status: 'closed'));
    });
    final container = await _openCash(tester, backend);
    expect(find.text(r'Efectivo esperado $600.00'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cash-close')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('close-counted')), '590');
    await tester.pump();
    await tester.tap(find.byKey(const Key('close-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('operation-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Caja cerrada'), findsOneWidget);
    expect(_location(container), '/cash/sessions/s-1');
    expect(find.byKey(const Key('report-difference')), findsOneWidget);
  });
}
