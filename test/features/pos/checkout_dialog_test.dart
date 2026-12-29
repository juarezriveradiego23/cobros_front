import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/memory_pos_cart_store.dart';
import '../../helpers/routing_http_adapter.dart';

const _confirm = Key('checkout-confirm');

MemoryPosCartStore _store() => MemoryPosCartStore()
  ..row = (
    cartJson: jsonEncode(
      Cart(
        lines: [PosVariant.fromJson(posVariantJson()).toCartLine(Decimal.one)],
      ).toJson(),
    ),
    pendingKey: null,
    pendingBody: null,
  );

Future<(ProviderContainer, MemoryPosCartStore)> _openCheckout(
  WidgetTester tester,
  FakeSalesBackend backend,
) async {
  final store = _store();
  final container = await pumpCommerceApp(
    tester,
    backend: backend,
    location: '/pos',
    store: store,
  );
  await tester.tap(find.byKey(const Key('pos-charge')));
  await tester.pumpAndSettle();
  expect(find.text(r'Total $252.40'), findsOneWidget);
  return (container, store);
}

/// Efectivo (línea 0, ya está) + tarjeta 200.00 con referencia.
Future<void> _cardAndCash(WidgetTester tester, {String cash = '100'}) async {
  await tester.tap(find.byKey(const Key('payment-add-card')));
  await tester.pump();
  await tester.enterText(find.byKey(const Key('payment-1-amount')), '200');
  await tester.enterText(
    find.byKey(const Key('payment-1-reference')),
    'AUT-123456',
  );
  await tester.enterText(find.byKey(const Key('payment-0-amount')), cash);
  await tester.pump();
}

List<String?> _keys(FakeSalesBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.method == 'POST' && r.uri.path == SalesApi.path)
      r.headers['Idempotency-Key'] as String?,
];

void main() {
  setUpAll(preloadTicketFonts);

  late FakeSalesBackend backend;

  setUp(() {
    backend = FakeSalesBackend();
    backend.adapter
      ..on('POST', posQuotePath, (_) => FakeResponse(200, quoteJson()))
      ..on('POST', SalesApi.path, (_) => FakeResponse(201, saleDetailJson()));
  });

  testWidgets('pago combinado tarjeta + efectivo: cambio 47.60 y venta '
      'terminada', (tester) async {
    final (container, store) = await _openCheckout(tester, backend);
    expect(buttonEnabled(tester, _confirm), isFalse);
    await _cardAndCash(tester);
    expect(find.text(r'Cambio $47.60'), findsOneWidget);
    expect(find.text('No captures el número de la tarjeta'), findsOneWidget);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    final body = backend.adapter.last('POST', SalesApi.path).data as Map;
    expect(body['payments'], [
      {'method': 'cash', 'amount': '100.00'},
      {'method': 'card', 'amount': '200.00', 'reference': 'AUT-123456'},
    ]);
    expect(body['expectedTotal'], '252.40');
    expect(currentLocation(container), '/pos/done/sale-1');
    expect(find.text('MATRIZ-000123'), findsOneWidget);
    expect(find.text(r'Cambio $47.60'), findsOneWidget);
    expect(find.byKey(const Key('ticket-share')), findsOneWidget);
    expect(find.byKey(const Key('ticket-whatsapp')), findsOneWidget);
    expect(store.row, isNull);
    expect(container.read(cartControllerProvider).cart.isEmpty, isTrue);
    await tester.tap(find.byKey(const Key('sale-done-new')));
    await tester.pumpAndSettle();
    expect(currentLocation(container), '/pos');
  });

  testWidgets('montos rápidos: Exacto, 260, 300, 400 y 500', (tester) async {
    await _openCheckout(tester, backend);
    expect(find.text(r'Exacto $252.40'), findsOneWidget);
    for (final amount in ['260.00', '300.00', '400.00', '500.00']) {
      expect(find.byKey(Key('quick-cash-$amount')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('quick-cash-300.00')));
    await tester.pump();
    expect(fieldText(tester, const Key('payment-0-amount')), '300.00');
    expect(find.text(r'Cambio $47.60'), findsOneWidget);
    expect(buttonEnabled(tester, _confirm), isTrue);
    // Con tarjeta de 200.00 el faltante en efectivo es 52.40.
    await tester.tap(find.byKey(const Key('payment-add-card')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('payment-1-amount')), '200');
    await tester.pump();
    expect(find.text(r'Exacto $52.40'), findsOneWidget);
    expect(find.byKey(const Key('quick-cash-60.00')), findsOneWidget);
  });

  testWidgets('pide supervisor cuando la cotización lo exige', (tester) async {
    backend.adapter.on(
      'POST',
      posQuotePath,
      (_) => FakeResponse(200, quoteJson(requiresAuthorization: true)),
    );
    await _openCheckout(tester, backend);
    expect(find.byKey(const Key('supervisor-username')), findsOneWidget);
    expect(find.byKey(const Key('supervisor-pin')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quick-cash-exact')));
    await tester.pump();
    expect(buttonEnabled(tester, _confirm), isFalse);
    await tester.enterText(
      find.byKey(const Key('supervisor-username')),
      'gerente',
    );
    await tester.enterText(find.byKey(const Key('supervisor-pin')), '135790');
    await tester.pump();
    expect(buttonEnabled(tester, _confirm), isTrue);
  });

  testWidgets('403 invalid_supervisor_credentials muestra el mensaje, vacía '
      'el PIN y el reintento usa la misma clave', (tester) async {
    backend.adapter.on(
      'POST',
      posQuotePath,
      (_) => FakeResponse(200, quoteJson(requiresAuthorization: true)),
    );
    var calls = 0;
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => ++calls == 1
          ? FakeResponse(
              403,
              errorJson(
                403,
                'invalid_supervisor_credentials',
                'Usuario o PIN del supervisor incorrectos',
              ),
            )
          : FakeResponse(201, saleDetailJson()),
    );
    final (container, _) = await _openCheckout(tester, backend);
    await tester.tap(find.byKey(const Key('quick-cash-exact')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('supervisor-username')),
      'gerente',
    );
    await tester.enterText(find.byKey(const Key('supervisor-pin')), '111111');
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(
      find.text('Usuario o PIN del supervisor incorrectos'),
      findsOneWidget,
    );
    expect(fieldText(tester, const Key('supervisor-pin')), '');
    expect(fieldText(tester, const Key('supervisor-username')), 'gerente');
    await tester.enterText(find.byKey(const Key('supervisor-pin')), '135790');
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_keys(backend), ['key-1', 'key-1']);
    final last = backend.adapter.last('POST', SalesApi.path).data as Map;
    expect(last['supervisor'], {'username': 'gerente', 'pin': '135790'});
    expect(currentLocation(container), '/pos/done/sale-1');
  });

  testWidgets('R6: un error con paymentLine deja el cobro abierto con los '
      'pagos y el mensaje junto al pago; el siguiente lleva clave nueva', (
    tester,
  ) async {
    var calls = 0;
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => ++calls == 1
          ? FakeResponse(
              400,
              errorJson(
                400,
                'invalid_payment_method',
                'La forma de pago no está disponible',
                extra: {'paymentLine': 2},
              ),
            )
          : FakeResponse(201, saleDetailJson()),
    );
    final (container, store) = await _openCheckout(tester, backend);
    await _cardAndCash(tester);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-total')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('payment-1-error'))).data,
      'La forma de pago no está disponible.',
    );
    expect(fieldText(tester, const Key('payment-1-amount')), '200');
    expect(fieldText(tester, const Key('payment-0-amount')), '100');
    expect(store.row?.pendingKey, isNull);
    expect(container.read(cartControllerProvider).pending, isNull);
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_keys(backend), ['key-1', 'key-2']);
    expect(currentLocation(container), '/pos/done/sale-1');
  });

  testWidgets('un error con la partida cierra el cobro y la marca en el '
      'carrito', (tester) async {
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => FakeResponse(
        409,
        errorJson(
          409,
          'variant_without_price',
          'La partida 1 (REF-600) no tiene precio',
          extra: {'line': 1},
        ),
      ),
    );
    final (container, _) = await _openCheckout(tester, backend);
    await tester.tap(find.byKey(const Key('quick-cash-exact')));
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-total')), findsNothing);
    expect(currentLocation(container), '/pos');
    expect(
      tester.widget<Text>(find.byKey(const Key('cart-line-0-error'))).data,
      'La partida 1 (REF-600) no tiene precio',
    );
  });

  testWidgets('un error de red deja el cobro abierto con "Reintentar" y la '
      'misma clave', (tester) async {
    var calls = 0;
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => ++calls == 1
          ? const FakeResponse.networkError()
          : FakeResponse(201, saleDetailJson()),
    );
    final (container, store) = await _openCheckout(tester, backend);
    await tester.tap(find.byKey(const Key('quick-cash-exact')));
    await tester.pump();
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(_confirm),
        matching: find.text('Reintentar'),
      ),
      findsOneWidget,
    );
    expect(store.row?.pendingKey, 'key-1');
    await tester.tap(find.byKey(_confirm));
    await tester.pumpAndSettle();
    expect(_keys(backend), ['key-1', 'key-1']);
    expect(currentLocation(container), '/pos/done/sale-1');
  });
}
