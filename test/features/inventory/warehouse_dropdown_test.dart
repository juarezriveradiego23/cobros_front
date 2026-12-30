import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

/// Tres almacenes activos: dos de la sucursal `b-1` y uno de `b-2`.
Future<void> _pump(
  WidgetTester tester, {
  String? branchId,
  String? value,
}) async {
  final backend = FakeInventoryBackend();
  backend.adapter.on(
    'GET',
    WarehousesApi.path,
    (_) => FakeResponse(200, [
      warehouseInfoJson(),
      warehouseInfoJson(
        id: 'w-2',
        code: 'bodega',
        name: 'Bodega',
        isDefault: false,
      ),
      warehouseInfoJson(
        id: 'w-3',
        code: 'norte',
        name: 'Norte',
        isDefault: false,
        branchId: 'b-2',
      ),
    ]),
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: backend.overrides,
      child: MaterialApp(
        home: Scaffold(
          body: Form(
            child: WarehouseDropdown(
              key: const Key('dropdown'),
              value: value,
              onChanged: (_) {},
              branchId: branchId,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('dropdown')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sin branchId ofrece los almacenes de todas las sucursales', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester);
    expect(find.text('Principal (principal)'), findsWidgets);
    expect(find.text('Bodega (bodega)'), findsWidgets);
    expect(find.text('Norte (norte)'), findsWidgets);
  });

  testWidgets('con branchId solo los de esa sucursal', (tester) async {
    await _pump(tester, branchId: 'b-1');
    await _open(tester);
    expect(find.text('Principal (principal)'), findsWidgets);
    expect(find.text('Bodega (bodega)'), findsWidgets);
    expect(find.text('Norte (norte)'), findsNothing);
  });

  testWidgets('un valor fuera del filtro queda sin elegir', (tester) async {
    await _pump(tester, branchId: 'b-1', value: 'w-3');
    expect(find.text('Norte (norte)'), findsNothing);
    final field = tester.widget<DropdownButtonFormField<String?>>(
      find.byType(DropdownButtonFormField<String?>),
    );
    expect(field.initialValue, isNull);
  });
}
