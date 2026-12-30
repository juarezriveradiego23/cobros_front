import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/inventory/data/warehouses_api.dart';
import 'package:cobros_front/features/purchases/data/purchases_api.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_purchases_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _permissions = {
  'purchases.read',
  'purchases.create',
  'purchases.receive_direct',
  'inventory.read',
  'inventory.read_costs',
  'suppliers.read',
};

Future<(ProviderContainer, FakePurchasesBackend)> _open(
  WidgetTester tester,
  String location, {
  FakePurchasesBackend? backend,
}) async {
  final b = backend ?? FakePurchasesBackend();
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: _permissions)),
    ),
    ...b.overrides,
  ]);
  container.read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
  // La lista de abajo carga en el último cuadro.
  await tester.pumpAndSettle();
  return (container, b);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Proveedor, almacén Principal y una partida de DEMOB-PIN-BL.
Future<void> _fillHeaderAndLine(WidgetTester tester) async {
  await _tap(tester, find.byKey(const Key('purchase-supplier')));
  await _tap(tester, find.byKey(const Key('supplier-option-sup-1')));
  await _tap(tester, find.byKey(const Key('purchase-warehouse')));
  await _tap(tester, find.text('Principal (principal)').last);
  await _tap(tester, find.byKey(const Key('purchase-add-line')));
  await _tap(tester, find.byKey(const Key('picker-option-v-pin')));
}

String? _textOf(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.enterText(find.byKey(key), text);
  await tester.pumpAndSettle();
}

/// Dos almacenes: Principal de `b-1` y Norte de otra sucursal (`b-2`).
FakePurchasesBackend _twoBranches() {
  final backend = FakePurchasesBackend();
  backend.adapter.on(
    'GET',
    WarehousesApi.path,
    (_) => FakeResponse(200, [
      warehouseInfoJson(),
      warehouseInfoJson(
        id: 'w-9',
        code: 'norte',
        name: 'Norte',
        isDefault: false,
        branchId: 'b-2',
      ),
    ]),
  );
  return backend;
}

void main() {
  testWidgets('los totales se recalculan en vivo con IVA por tasa', (
    tester,
  ) async {
    await _open(tester, '/purchases/new');
    expect(find.text('Nueva orden de compra'), findsOneWidget);
    await _fillHeaderAndLine(tester);
    expect(find.text('Mayorista del Norte'), findsOneWidget);
    expect(find.text('Crédito 30 días'), findsOneWidget);
    expect(find.byKey(const Key('purchase-totals-pending')), findsOneWidget);

    await _enter(tester, const Key('purchase-line-0-quantity'), '4');
    await _enter(tester, const Key('purchase-line-0-cost'), '310');
    expect(find.text('Subtotal \$1,240.00'), findsOneWidget);
    expect(
      find.text('IVA 16 %: base \$1,240.00, IVA \$198.40'),
      findsOneWidget,
    );
    expect(find.text('Total \$1,438.40'), findsOneWidget);
    expect(
      find.text('Importe \$1,240.00 + IVA \$198.40 = \$1,438.40'),
      findsOneWidget,
    );

    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const Key('purchase-line-0-tax')),
        matching: find.text('IVA 16 %'),
      ),
    );
    await _tap(tester, find.text('IVA 0 %').last);
    expect(find.text('IVA 0 %: base \$1,240.00, IVA \$0.00'), findsOneWidget);
    expect(find.text('Total \$1,240.00'), findsOneWidget);
  });

  testWidgets('el error de descuento de la calculadora sale junto a la '
      'partida', (tester) async {
    await _open(tester, '/purchases/new');
    await _fillHeaderAndLine(tester);
    await _enter(tester, const Key('purchase-line-0-quantity'), '4');
    await _enter(tester, const Key('purchase-line-0-cost'), '310');

    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const Key('purchase-line-0-discount-type')),
        matching: find.text('Monto'),
      ),
    );
    await _enter(tester, const Key('purchase-line-0-discount'), '2000');
    expect(
      _textOf(tester, const Key('purchase-line-0-error')),
      'El descuento de la partida 1 debe ser mayor que 0 y no puede '
      'superar su importe',
    );
    expect(find.textContaining('Total \$'), findsNothing);

    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const Key('purchase-line-0-discount-type')),
        matching: find.text('%'),
      ),
    );
    await _enter(tester, const Key('purchase-line-0-discount'), '10');
    expect(find.byKey(const Key('purchase-line-0-error')), findsNothing);
    expect(find.text('Descuento -\$124.00'), findsOneWidget);
    expect(find.text('Total \$1,294.56'), findsOneWidget);
  });

  testWidgets('guardar manda el borrador y vuelve con el id', (tester) async {
    final (container, backend) = await _open(tester, '/purchases/new');
    backend.adapter.on(
      'POST',
      PurchasesApi.path,
      (_) => FakeResponse(201, purchaseOrderDetailJson()),
    );
    await _fillHeaderAndLine(tester);
    await _enter(tester, const Key('purchase-line-0-quantity'), '4');
    await _enter(tester, const Key('purchase-line-0-cost'), '310.5');
    await _enter(tester, const Key('purchase-notes'), 'Urgente');
    await _tap(tester, find.byKey(const Key('purchase-save')));

    expect(backend.adapter.last('POST', PurchasesApi.path).data, {
      'supplierId': 'sup-1',
      'warehouseId': 'w-1',
      'notes': 'Urgente',
      'expectedDate': null,
      'items': [
        {
          'variantId': 'v-pin',
          'quantity': '4',
          'unitCost': '310.5000',
          'taxProfile': 'IVA_16',
        },
      ],
    });
    expect(container.read(appRouterProvider).state.uri.path, '/purchases');
  });

  testWidgets('un error de la API con línea se muestra junto a la partida', (
    tester,
  ) async {
    final (_, backend) = await _open(tester, '/purchases/new');
    backend.adapter.on(
      'POST',
      PurchasesApi.path,
      (_) => FakeResponse(
        400,
        errorJson(
          400,
          'invalid_variant',
          'La variante de la partida 1 está inactiva',
          extra: {'line': 1},
        ),
      ),
    );
    await _fillHeaderAndLine(tester);
    await _enter(tester, const Key('purchase-line-0-quantity'), '1');
    await _enter(tester, const Key('purchase-line-0-cost'), '310');
    await _tap(tester, find.byKey(const Key('purchase-save')));
    expect(
      _textOf(tester, const Key('purchase-line-0-error')),
      'La variante de la partida 1 está inactiva.',
    );
  });

  testWidgets('al editar, un almacén de otra sucursal no aparece; al crear '
      'sí', (tester) async {
    final (container, backend) = await _open(
      tester,
      '/purchases/po-1/edit',
      backend: _twoBranches(),
    );
    expect(find.text('Editar orden de compra'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('purchase-warehouse')));
    expect(find.text('Principal (principal)'), findsWidgets);
    expect(find.text('Norte (norte)'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    backend.adapter.on(
      'PUT',
      purchaseOrderPath('po-1'),
      (_) => FakeResponse(200, purchaseOrderDetailJson(version: 2)),
    );
    await _tap(tester, find.byKey(const Key('purchase-save')));
    final body = backend.adapter.last('PUT', purchaseOrderPath('po-1')).data;
    expect(body['warehouseId'], 'w-1');
    expect(body['items'], [
      {
        'variantId': 'v-pin',
        'quantity': '4',
        'unitCost': '310.0000',
        'taxProfile': 'IVA_16',
      },
    ]);

    container.read(appRouterProvider).go('/purchases/new');
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('purchase-warehouse')));
    expect(find.text('Norte (norte)'), findsWidgets);
  });

  testWidgets('recepción directa: condición del proveedor, resumen y '
      'cuerpo con la factura', (tester) async {
    final (container, backend) = await _open(tester, '/purchases/direct');
    backend.adapter.on(
      'POST',
      PurchasesApi.directPath,
      (_) => FakeResponse(
        201,
        receiptOperationJson(
          document: purchaseOrderDetailJson(
            id: 'po-2',
            status: 'received',
            origin: 'direct',
          ),
        ),
      ),
    );
    expect(find.text('Recepción directa'), findsOneWidget);
    expect(find.byKey(const Key('purchase-expected-date')), findsNothing);
    await _fillHeaderAndLine(tester);
    await _enter(tester, const Key('purchase-line-0-quantity'), '2');
    await _enter(tester, const Key('purchase-line-0-cost'), '310');
    await _enter(tester, const Key('invoice-folio'), 'F-100');
    expect(find.byKey(const Key('payment-credit-days')), findsOneWidget);
    expect(find.textContaining('Vence '), findsOneWidget);

    await _tap(tester, find.byKey(const Key('purchase-direct-submit')));
    expect(find.text('1 partida · Total \$719.20'), findsOneWidget);
    expect(find.text('Factura F-100'), findsOneWidget);
    expect(find.textContaining('Crédito 30 días · vence '), findsOneWidget);
    await _tap(tester, find.byKey(const Key('operation-confirm')));

    final request = backend.adapter.last('POST', PurchasesApi.directPath);
    expect(request.headers['Idempotency-Key'], 'key-1');
    expect(request.data, {
      'supplierId': 'sup-1',
      'warehouseId': 'w-1',
      'items': [
        {
          'variantId': 'v-pin',
          'quantity': '2',
          'unitCost': '310.0000',
          'taxProfile': 'IVA_16',
        },
      ],
      'invoiceFolio': 'F-100',
      'paymentTerms': 'credit',
      'creditDays': 30,
    });
    expect(container.read(appRouterProvider).state.uri.path, '/purchases');
  });
}
