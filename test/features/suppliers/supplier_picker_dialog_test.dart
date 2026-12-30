import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';
import 'package:cobros_front/features/suppliers/presentation/widgets/supplier_picker_dialog.dart';

import '../../helpers/fake_suppliers_api.dart';
import '../../helpers/routing_http_adapter.dart';

/// Abre el diálogo desde un botón y guarda lo elegido en [picked].
Future<FakeSuppliersBackend> _pump(
  WidgetTester tester, {
  bool includeInactive = false,
  required List<SupplierSummary?> picked,
}) async {
  final backend = FakeSuppliersBackend();
  backend.adapter.on(
    'GET',
    SuppliersApi.path,
    (_) => FakeResponse(200, {
      'items': [
        supplierSummaryJson(),
        supplierSummaryJson(
          id: 'sup-2',
          legalName: 'Tornillos del Sur, S.A.',
          tradeName: null,
          rfc: null,
          creditDays: 0,
          isActive: false,
        ),
      ],
      'total': 2,
      'page': 1,
      'pageSize': 50,
    }),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: backend.overrides,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked.add(
                await SupplierPickerDialog.show(
                  context,
                  includeInactive: includeInactive,
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
  return backend;
}

Map<String, String> _query(FakeSuppliersBackend b) =>
    b.adapter.last('GET', SuppliersApi.path).uri.queryParameters;

void main() {
  testWidgets('por defecto pide status=active y cierra con el elegido', (
    tester,
  ) async {
    final picked = <SupplierSummary?>[];
    final backend = await _pump(tester, picked: picked);
    expect(_query(backend)['status'], 'active');
    expect(find.text('Inactivo'), findsNothing);
    expect(
      find.text(
        'Ferretería Mayorista del Norte, S.A. de C.V. · FMN020202CD2 · '
        'Crédito 30 días',
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('supplier-picker-search')),
      'norte',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_query(backend)['search'], 'norte');

    await tester.tap(find.byKey(const Key('supplier-option-sup-1')));
    await tester.pumpAndSettle();
    expect(picked.single?.id, 'sup-1');
    expect(picked.single?.creditDays, 30);
  });

  testWidgets('con includeInactive pide status=all y marca "Inactivo"', (
    tester,
  ) async {
    final picked = <SupplierSummary?>[];
    final backend = await _pump(tester, includeInactive: true, picked: picked);
    expect(_query(backend)['status'], 'all');
    expect(
      find.descendant(
        of: find.byKey(const Key('supplier-option-sup-2')),
        matching: find.text('Inactivo'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('supplier-option-sup-1')),
        matching: find.text('Inactivo'),
      ),
      findsNothing,
    );
    expect(find.text('Sin RFC · Contado'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(picked.single, isNull);
  });
}
