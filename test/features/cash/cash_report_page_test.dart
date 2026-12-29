import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/cash/presentation/cash_report_page.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/routing_http_adapter.dart';

void main() {
  setUpAll(preloadTicketFonts);

  testWidgets('Descargar PDF entrega el esperado del corte y, al invalidarlo, '
      'el esperado nuevo', (tester) async {
    final backend = FakeSalesBackend();
    var expected = '600.00';
    backend.adapter.on(
      'GET',
      cashReportPath('s-1'),
      (_) => FakeResponse(200, cashReportJson(expectedCash: expected)),
    );
    final exporter = FakeDocumentExporter();
    await pumpCommerce(
      tester,
      backend: backend,
      exporter: exporter,
      permissions: const {'reports.cash'},
      home: const CashReportPage(sessionId: 's-1'),
    );
    expect(find.text(r'Esperado $600.00'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('report-save')), isTrue);
    await tester.tap(find.byKey(const Key('report-save')));
    await tester.pumpAndSettle();
    expect(exporter.saved.single.filename, startsWith('corte-caja-1-'));
    expect(pdfText(exporter.saved.single.bytes), contains(r'$600.00'));
    expect(find.text('PDF guardado en /tmp/ticket.pdf'), findsOneWidget);

    expected = '640.00';
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CashReportPage)),
    );
    container.invalidate(cashReportProvider('s-1'));
    await tester.pumpAndSettle();
    expect(find.text(r'Esperado $640.00'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('report-save')), isTrue);
    await tester.tap(find.byKey(const Key('report-save')));
    await tester.pumpAndSettle();
    expect(exporter.saved, hasLength(2));
    final text = pdfText(exporter.saved.last.bytes);
    expect(text, contains(r'$640.00'));
    expect(text, isNot(contains(r'$600.00')));
  });

  testWidgets('403 permission_denied muestra el mensaje con "Volver"', (
    tester,
  ) async {
    final backend = FakeSalesBackend();
    backend.adapter.on(
      'GET',
      cashReportPath('s-1'),
      (_) => const FakeResponse(403, {
        'statusCode': 403,
        'message': 'No tienes permiso para esta acción',
        'errorCode': 'permission_denied',
      }),
    );
    await pumpCommerce(
      tester,
      backend: backend,
      permissions: const {'cash.close'},
      home: const CashReportPage(sessionId: 's-1'),
    );
    expect(find.byKey(const Key('report-error')), findsOneWidget);
    expect(find.text('Volver'), findsOneWidget);
  });
}
