import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/widgets/whatsapp_dialog.dart';

/// Abre el diálogo y devuelve una función que lee lo que devolvió al cerrar.
Future<({String? phone})? Function()> _open(
  WidgetTester tester, {
  List<({String label, String phone})> suggestions = const [],
}) async {
  ({String? phone})? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await WhatsappDialog.show(
              context,
              suggestions: suggestions,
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

String _phoneText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('whatsapp-phone')))
    .controller!
    .text;

void main() {
  testWidgets('sin sugerencias se ve como antes', (tester) async {
    await _open(tester);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text(whatsappLinkNotice), findsOneWidget);
  });

  testWidgets('una sugerencia llena el campo, sigue editable y se normaliza', (
    tester,
  ) async {
    final result = await _open(
      tester,
      suggestions: const [
        (label: 'Proveedor', phone: '81 1234 5678'),
        (label: 'Laura Méndez', phone: '8187654321'),
      ],
    );
    expect(find.text('Proveedor · 81 1234 5678'), findsOneWidget);
    expect(find.text('Laura Méndez · 8187654321'), findsOneWidget);
    expect(find.text(whatsappLinkNotice), findsOneWidget);

    await tester.tap(find.byKey(const Key('whatsapp-suggestion-1')));
    await tester.pump();
    expect(_phoneText(tester), '8187654321');
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('whatsapp-suggestion-1')))
          .selected,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('whatsapp-suggestion-0')));
    await tester.pump();
    expect(_phoneText(tester), '81 1234 5678');
    await tester.tap(find.byKey(const Key('whatsapp-send')));
    await tester.pumpAndSettle();
    expect(result(), (phone: '528112345678'));
  });

  testWidgets('el número sugerido se puede corregir a mano', (tester) async {
    final result = await _open(
      tester,
      suggestions: const [(label: 'Proveedor', phone: '8112345678')],
    );
    await tester.tap(find.byKey(const Key('whatsapp-suggestion-0')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('whatsapp-phone')),
      '5512345678',
    );
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('whatsapp-suggestion-0')))
          .selected,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('whatsapp-send')));
    await tester.pumpAndSettle();
    expect(result(), (phone: '525512345678'));
  });
}
