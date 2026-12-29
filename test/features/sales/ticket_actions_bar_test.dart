import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_actions_bar.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';
import 'package:cobros_front/shared/widgets/pdf_actions_bar.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_document_exporter.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/pdf_text.dart';

final SaleDetail _sale = SaleDetail.fromJson(saleDetailJson());
final SaleDetail _cancelled = SaleDetail.fromJson(
  saleDetailJson(status: 'cancelled'),
);

/// Cambia el detalle que recibe la barra sin desmontarla.
class _Host extends StatefulWidget {
  const _Host({super.key, required this.initial});

  final SaleDetail initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late SaleDetail sale = widget.initial;

  void show(SaleDetail next) => setState(() => sale = next);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TicketActionsBar(
        content: buildTicketContent(sale),
        whatsappText: whatsappTicketText(sale),
      ),
    ),
  );
}

final _hostKey = GlobalKey<_HostState>();

Future<FakeDocumentExporter> _pump(
  WidgetTester tester, {
  FakeDocumentExporter? exporter,
  RollPdfBuilder? builder,
}) async {
  final fake = exporter ?? FakeDocumentExporter();
  await pumpCommerce(
    tester,
    backend: FakeSalesBackend(),
    exporter: fake,
    home: _Host(key: _hostKey, initial: _sale),
    overrides: [
      if (builder != null) rollPdfBuilderProvider.overrideWithValue(builder),
    ],
  );
  return fake;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(preloadTicketFonts);

  test('TicketContent y TicketRow tienen igualdad por valor', () {
    expect(buildTicketContent(_sale), buildTicketContent(_sale));
    expect(
      buildTicketContent(_sale).hashCode,
      buildTicketContent(_sale).hashCode,
    );
    expect(buildTicketContent(_sale), isNot(buildTicketContent(_cancelled)));
    expect(const TicketRow('a', bold: true), const TicketRow('a', bold: true));
    expect(const TicketRow('a'), isNot(const TicketRow('a', bold: true)));
  });

  testWidgets('cada falla de exportación muestra su mensaje y la pantalla '
      'sigue abierta', (tester) async {
    final exporter = await _pump(
      tester,
      exporter: FakeDocumentExporter(
        shareOutcome: const ShareOutcome.failed(ExportMessages.shareFailed),
        saveOutcome: const SaveOutcome.failed(ExportMessages.saveFailed),
        printOutcome: const ActionOutcome.failed(ExportMessages.printFailed),
      ),
    );
    for (final (key, message) in [
      ('ticket-share', 'No se pudo compartir el PDF; usa Descargar PDF'),
      ('ticket-save', 'No se pudo guardar el PDF'),
      ('ticket-print', 'No se pudo imprimir; descarga el PDF'),
    ]) {
      await _tap(tester, key);
      expect(find.text(message), findsOneWidget, reason: key);
      ScaffoldMessenger.of(tester.element(find.byType(TicketActionsBar)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }
    expect(find.byType(TicketActionsBar), findsOneWidget);
    expect(exporter.shared.single.filename, 'ticket-MATRIZ-000123.pdf');
    expect(exporter.saved, hasLength(1));
    expect(exporter.printed, hasLength(1));
  });

  testWidgets('WhatsApp que no abre ofrece Copiar el texto', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final exporter = await _pump(
      tester,
      exporter: FakeDocumentExporter(
        openUrlOutcome: const ActionOutcome.failed(
          ExportMessages.whatsappFailed,
        ),
      ),
    );
    await _tap(tester, 'ticket-whatsapp');
    expect(find.text(whatsappLinkNotice), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('whatsapp-phone')),
      '55 1234 5678',
    );
    await tester.pump();
    await _tap(tester, 'whatsapp-send');
    expect(
      exporter.openedUrls.single.toString(),
      startsWith('https://wa.me/525512345678?text='),
    );
    expect(
      find.text('No se pudo abrir WhatsApp; copia el texto'),
      findsOneWidget,
    );
    await tester.tap(find.text('Copiar'));
    await tester.pumpAndSettle();
    expect(copied, whatsappTicketText(_sale));
    expect(find.byType(TicketActionsBar), findsOneWidget);
  });

  testWidgets('cancelar no muestra mensaje', (tester) async {
    await _pump(
      tester,
      exporter: FakeDocumentExporter(
        shareOutcome: const ShareOutcome.cancelled(),
        saveOutcome: const SaveOutcome.cancelled(),
      ),
    );
    await _tap(tester, 'ticket-share');
    await _tap(tester, 'ticket-save');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('si la generación del PDF falla, avisa con Reintentar y '
      'WhatsApp sigue disponible', (tester) async {
    var fail = true;
    final exporter = await _pump(
      tester,
      builder: (content, {required compress}) async {
        if (fail) throw StateError('sin fuentes');
        return Uint8List.fromList('%PDF-1.4'.codeUnits);
      },
    );
    expect(find.text('No se pudo generar el PDF'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('ticket-share')), isTrue);
    expect(buttonEnabled(tester, const Key('ticket-whatsapp')), isTrue);
    fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await _tap(tester, 'ticket-share');
    expect(exporter.shared.single.bytes.first, 0x25);
  });

  testWidgets('con otro contenido, Compartir entrega el PDF nuevo y WhatsApp '
      'el texto nuevo', (tester) async {
    final exporter = await _pump(tester);
    await _tap(tester, 'ticket-share');
    expect(pdfText(exporter.shared.last.bytes), isNot(contains('CANCELADA')));

    _hostKey.currentState!.show(_cancelled);
    await tester.pump();
    // Mientras regenera, los botones de PDF están deshabilitados.
    expect(buttonEnabled(tester, const Key('ticket-share')), isFalse);
    await tester.pumpAndSettle();
    await _tap(tester, 'ticket-share');
    final text = pdfText(exporter.shared.last.bytes);
    expect(text, contains('CANCELADA'));
    expect(text, contains('El cliente devolvió el producto'));

    await _tap(tester, 'ticket-whatsapp');
    await _tap(tester, 'whatsapp-send');
    expect(
      Uri.decodeComponent(exporter.openedUrls.last.query),
      contains('CANCELADA'),
    );
  });
}
