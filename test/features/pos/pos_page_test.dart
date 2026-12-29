import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/presentation/open_session_form.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';

import '../../helpers/commerce_harness.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/memory_pos_cart_store.dart';
import '../../helpers/routing_http_adapter.dart';

final _search = find.byKey(const Key('pos-search'));

Cart _cartOf(Map<String, dynamic> variant) =>
    Cart(lines: [PosVariant.fromJson(variant).toCartLine(Decimal.one)]);

Future<void> _enter(WidgetTester tester, String text) async {
  await tester.enterText(_search, text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

void main() {
  late FakeSalesBackend backend;

  setUp(() {
    backend = FakeSalesBackend();
    backend.adapter
      ..on(
        'GET',
        posByCodePath('REF-600'),
        (_) => FakeResponse(200, posVariantJson()),
      )
      ..on(
        'GET',
        posVariantsPath,
        (_) => FakeResponse(200, pageJson([posVariantJson()])),
      )
      ..on('POST', posQuotePath, (_) => FakeResponse(200, quoteJson()));
  });

  testWidgets('Enter con un SKU lo agrega, limpia la búsqueda y deja el foco', (
    tester,
  ) async {
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    expect(find.text('El carrito está vacío'), findsOneWidget);
    await _enter(tester, 'REF-600');
    expect(backend.adapter.count('GET', posByCodePath('REF-600')), 1);
    expect(find.byKey(const Key('cart-line-0')), findsOneWidget);
    expect(find.byKey(const Key('pos-total')), findsOneWidget);
    expect(fieldText(tester, const Key('pos-search')), '');
    final field = tester.widget<TextField>(_search);
    expect(field.focusNode?.hasFocus, isTrue);
    // Otra vez el mismo: suma 1.
    await _enter(tester, 'REF-600');
    expect(find.text('2 pza'), findsOneWidget);
  });

  testWidgets('Enter con "coca cola" busca por texto sin byCode ni error', (
    tester,
  ) async {
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    await _enter(tester, 'coca cola');
    expect(
      backend.adapter.requests.where((r) => r.uri.path.contains('/by-code/')),
      isEmpty,
    );
    expect(backend.adapter.last('GET', posVariantsPath).uri.queryParameters, {
      'search': 'coca cola',
      'page': '1',
      'pageSize': '20',
    });
    expect(find.byKey(const Key('pos-result-v-1')), findsOneWidget);
    expect(find.byKey(const Key('pos-search-message')), findsNothing);
  });

  testWidgets('Enter con un código válido que da 404 busca por texto sin '
      'error', (tester) async {
    backend.adapter.on(
      'GET',
      posByCodePath('7500000000000'),
      (_) => FakeResponse(
        404,
        errorJson(404, 'variant_not_found', 'No hay variante'),
      ),
    );
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    await _enter(tester, '7500000000000');
    expect(backend.adapter.count('GET', posByCodePath('7500000000000')), 1);
    expect(
      backend.adapter
          .last('GET', posVariantsPath)
          .uri
          .queryParameters['search'],
      '7500000000000',
    );
    expect(find.byKey(const Key('pos-search-message')), findsNothing);
    expect(find.byKey(const Key('pos-result-v-1')), findsOneWidget);
  });

  testWidgets('sin resultados avisa; con total 35 pide escribir más letras y '
      'no hay "Cargar más"', (tester) async {
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    backend.adapter.on(
      'GET',
      posVariantsPath,
      (_) => FakeResponse(200, pageJson([])),
    );
    await _enter(tester, 'nada que ver');
    expect(find.text('Sin resultados para «nada que ver»'), findsOneWidget);
    backend.adapter.on(
      'GET',
      posVariantsPath,
      (_) => FakeResponse(
        200,
        pageJson([
          for (var i = 0; i < 20; i++)
            posVariantJson(variantId: 'v-$i', sku: 'SKU-$i'),
        ], total: 35),
      ),
    );
    await _enter(tester, 'refresco');
    expect(find.text('Hay más resultados; escribe más letras'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
  });

  testWidgets('escribir sin Enter busca por texto tras el debounce', (
    tester,
  ) async {
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    await tester.enterText(_search, ' refresco ');
    await tester.pump(const Duration(milliseconds: 100));
    expect(backend.adapter.count('GET', posVariantsPath), 0);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(
      backend.adapter
          .last('GET', posVariantsPath)
          .uri
          .queryParameters['search'],
      'refresco',
    );
  });

  testWidgets('R2: Enter con un código sin precio no agrega y avisa', (
    tester,
  ) async {
    backend.adapter.on(
      'GET',
      posByCodePath('REF-600'),
      (_) => FakeResponse(200, posVariantJson(price: null)),
    );
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    await _enter(tester, 'REF-600');
    expect(
      find.text('REF-600 no tiene precio; no se puede vender'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('cart-line-0')), findsNothing);
    expect(tester.widget<TextField>(_search).focusNode?.hasFocus, isTrue);
  });

  testWidgets('aviso "Sin existencia registrada" si la cantidad pasa de la '
      'existencia', (tester) async {
    backend.adapter.on(
      'GET',
      posByCodePath('REF-600'),
      (_) => FakeResponse(200, posVariantJson(onHand: '0')),
    );
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    await _enter(tester, 'REF-600');
    expect(find.text('Sin existencia registrada'), findsOneWidget);
  });

  testWidgets('R3: sin sesión no hay búsqueda, va "Abrir caja" y el carrito '
      'recuperado es de solo lectura', (tester) async {
    backend.withoutSession();
    final container = await pumpCommerceApp(
      tester,
      backend: backend,
      location: '/pos',
      store: MemoryPosCartStore()
        ..row = (
          cartJson: jsonEncode(_cartOf(posVariantJson()).toJson()),
          pendingKey: null,
          pendingBody: null,
        ),
    );
    expect(_search, findsNothing);
    expect(find.text('No tienes la caja abierta'), findsOneWidget);
    expect(find.byKey(const Key('cart-line-0')), findsOneWidget);
    expect(buttonEnabled(tester, const Key('cart-line-0-plus')), isFalse);
    expect(buttonEnabled(tester, const Key('pos-charge')), isFalse);
    backend.adapter.on(
      'GET',
      '/api/v1/cash-registers',
      (_) => FakeResponse(200, [cashRegisterJson()]),
    );
    backend.adapter.on(
      'GET',
      '/api/v1/cash-sessions',
      (_) => FakeResponse(200, pageJson([])),
    );
    await tester.tap(find.byKey(const Key('pos-open-cash')));
    await tester.pumpAndSettle();
    expect(currentLocation(container), '/cash');
  });

  testWidgets('R3: un 409 cash_session_required en la búsqueda vuelve a '
      'consultar la sesión', (tester) async {
    await pumpCommerceApp(tester, backend: backend, location: '/pos');
    backend.adapter.on(
      'GET',
      posByCodePath('REF-600'),
      (_) => FakeResponse(
        409,
        errorJson(409, 'cash_session_required', 'No hay sesión'),
      ),
    );
    backend.withoutSession();
    await _enter(tester, 'REF-600');
    expect(find.text('No tienes la caja abierta'), findsOneWidget);
    expect(_search, findsNothing);
  });

  testWidgets('F9 abre el cobro y F2 enfoca la búsqueda', (tester) async {
    await pumpCommerceApp(
      tester,
      backend: backend,
      location: '/pos',
      store: MemoryPosCartStore()
        ..row = (
          cartJson: jsonEncode(_cartOf(posVariantJson()).toJson()),
          pendingKey: null,
          pendingBody: null,
        ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-total')), findsOneWidget);
    expect(backend.adapter.count('POST', posQuotePath), 1);
    await tester.tap(find.byKey(const Key('checkout-cancel')));
    await tester.pumpAndSettle();
    // Tab lleva el foco a otro control del POS.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(tester.widget<TextField>(_search).focusNode?.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pump();
    expect(tester.widget<TextField>(_search).focusNode?.hasFocus, isTrue);
  });

  for (final size in const [Size(1280, 800), Size(400, 800)]) {
    testWidgets('con el aviso "Caja abierta" visible, "Cobrar (F9)" no queda '
        'tapado y abre el cobro (${size.width.toInt()} px)', (tester) async {
      await pumpCommerceApp(
        tester,
        backend: backend,
        location: '/pos',
        store: MemoryPosCartStore()
          ..row = (
            cartJson: jsonEncode(_cartOf(posVariantJson()).toJson()),
            pendingKey: null,
            pendingBody: null,
          ),
      );
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final charge = find.byKey(const Key('pos-charge'));
      ScaffoldMessenger.of(tester.element(charge))
          .showSnackBar(cashOpenedSnackBar());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // El aviso dentro del Scaffold del POS.
      final posScaffold = find
          .ancestor(of: charge, matching: find.byType(Scaffold))
          .first;
      final snackText = find.descendant(
        of: posScaffold,
        matching: find.text('Caja abierta'),
      );
      final snack = find
          .ancestor(of: snackText, matching: find.byType(Material))
          .first;
      expect(snack, findsOneWidget);
      final snackRect = tester.getRect(snack);
      final chargeRect = tester.getRect(charge);
      expect(snackRect.overlaps(chargeRect), isFalse);
      expect(snackRect.bottom, lessThanOrEqualTo(chargeRect.top));

      final hit = tester.hitTestOnBinding(chargeRect.center);
      final button = tester.renderObject(charge);
      expect(hit.path.any((entry) => entry.target == button), isTrue);

      await tester.tapAt(chargeRect.center);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('checkout-total')), findsOneWidget);
      expect(snackText, findsOneWidget);
    });
  }

  group('cobro pendiente', () {
    MemoryPosCartStore pendingStore() => MemoryPosCartStore()
      ..seedPending(
        _cartOf(posVariantJson()),
        PendingCharge(
          key: 'pending-key',
          body: jsonEncode({
            'items': [
              {'variantId': 'v-1', 'quantity': '1'},
            ],
            'payments': [
              {'method': 'cash', 'amount': '200.00'},
            ],
            'expectedTotal': '116.00',
          }),
        ),
      );

    testWidgets('muestra el banner y el carrito es de solo lectura', (
      tester,
    ) async {
      await pumpCommerceApp(
        tester,
        backend: backend,
        location: '/pos',
        store: pendingStore(),
      );
      expect(find.text('Hay un cobro sin confirmar'), findsOneWidget);
      expect(buttonEnabled(tester, const Key('cart-line-0-plus')), isFalse);
      expect(buttonEnabled(tester, const Key('pos-charge')), isFalse);
    });

    testWidgets('"Reintentar" con 403 discount_authorization_required abre '
        'SupervisorAuthDialog y "Cancelar" deja el banner', (tester) async {
      backend.adapter.on(
        'POST',
        SalesApi.path,
        (_) => FakeResponse(
          403,
          errorJson(
            403,
            'discount_authorization_required',
            'El descuento supera el límite',
          ),
        ),
      );
      final store = pendingStore();
      await pumpCommerceApp(
        tester,
        backend: backend,
        location: '/pos',
        store: store,
      );
      await tester.tap(find.byKey(const Key('pending-retry')));
      await tester.pumpAndSettle();
      final request = backend.adapter.last('POST', SalesApi.path);
      expect(request.headers['Idempotency-Key'], 'pending-key');
      expect((request.data as Map).containsKey('supervisor'), isFalse);
      expect(find.byKey(const Key('supervisor-auth-message')), findsOneWidget);
      await tester.tap(find.byKey(const Key('supervisor-auth-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Hay un cobro sin confirmar'), findsOneWidget);
      expect(store.row?.pendingKey, 'pending-key');
    });

    testWidgets('autorizar desde el banner reenvía la misma clave con el '
        'supervisor y lleva a la venta terminada', (tester) async {
      var calls = 0;
      backend.adapter.on(
        'POST',
        SalesApi.path,
        (_) => ++calls == 1
            ? FakeResponse(
                403,
                errorJson(
                  403,
                  'discount_authorization_required',
                  'El descuento supera el límite',
                ),
              )
            : FakeResponse(201, saleDetailJson()),
      );
      final store = pendingStore();
      final container = await pumpCommerceApp(
        tester,
        backend: backend,
        location: '/pos',
        store: store,
      );
      await tester.tap(find.byKey(const Key('pending-retry')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('supervisor-auth-username')),
        'gerente',
      );
      await tester.enterText(
        find.byKey(const Key('supervisor-auth-pin')),
        '135790',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('supervisor-auth-confirm')));
      await tester.pumpAndSettle();
      final request = backend.adapter.last('POST', SalesApi.path);
      expect(request.headers['Idempotency-Key'], 'pending-key');
      expect((request.data as Map)['supervisor'], {
        'username': 'gerente',
        'pin': '135790',
      });
      expect(currentLocation(container), '/pos/done/sale-1');
      expect(store.row, isNull);
    });

    testWidgets('"Descartar" pide confirmación y borra el pendiente', (
      tester,
    ) async {
      final store = pendingStore();
      await pumpCommerceApp(
        tester,
        backend: backend,
        location: '/pos',
        store: store,
      );
      await tester.tap(find.byKey(const Key('pending-discard')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Si el cobro sí se registró, búscalo en Ventas antes de cobrar otra '
          'vez.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('pending-discard-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Hay un cobro sin confirmar'), findsNothing);
      expect(store.row?.pendingKey, isNull);
      expect(buttonEnabled(tester, const Key('cart-line-0-plus')), isTrue);
    });
  });
}
