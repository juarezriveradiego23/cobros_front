import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/checkout_controller.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_sales_api.dart';
import '../../helpers/routing_http_adapter.dart';

final RegExp _instant = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$',
);

/// Pagos del ejemplo de §9.1: tarjeta 200.00 + efectivo 100.00 sobre 252.40.
final List<PaymentInput> _payments = [
  PaymentInput(
    PaymentMethod.card,
    Decimal.parse('200.00'),
    reference: 'AUT-123456',
  ),
  PaymentInput(PaymentMethod.cash, Decimal.parse('100.00')),
];

const _supervisor = SupervisorCredentials(username: 'Gerente', pin: '135790');

FakeResponse _supervisorRequired() => FakeResponse(
  403,
  errorJson(
    403,
    'discount_authorization_required',
    'El descuento supera el límite',
    extra: {'maxDiscountPercent': '20.83', 'limitPercent': '10.00'},
  ),
);

/// Base compartida por los "reinicios" de la app.
AppDatabase _database() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

Future<ProviderContainer> _start(
  AppDatabase db,
  FakeSalesBackend backend,
) async {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(
        testUser(permissions: const {'sales.create'}),
      ),
      ...backend.overrides,
    ],
  );
  addTearDown(container.dispose);
  container.listen(cartControllerProvider, (_, _) {});
  for (var i = 0; !container.read(cartControllerProvider).loaded; i++) {
    if (i > 200) fail('El carrito no se cargó');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  return container;
}

/// Carrito con la partida 1 del caso A y la cotización del caso A.
Future<void> _cartWithQuote(ProviderContainer c) async {
  c
      .read(cartControllerProvider.notifier)
      .add(PosVariant.fromJson(posVariantJson()));
  final result = await c.read(checkoutControllerProvider.notifier).quote();
  expect(result, isA<QuoteReady>());
}

List<Map<String, dynamic>> _saleBodies(FakeSalesBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.method == 'POST' && r.uri.path == SalesApi.path)
      Map<String, dynamic>.from(r.data as Map),
];

List<String?> _saleKeys(FakeSalesBackend backend) => [
  for (final r in backend.adapter.requests)
    if (r.method == 'POST' && r.uri.path == SalesApi.path)
      r.headers['Idempotency-Key'] as String?,
];

Future<StoredCart?> _stored(AppDatabase db) =>
    PosCartStore(db).load('o-1', 'u-1');

void main() {
  late FakeSalesBackend backend;

  setUp(() {
    backend = FakeSalesBackend();
    backend.adapter.on(
      'POST',
      posQuotePath,
      (_) => FakeResponse(200, quoteJson()),
    );
  });

  test(
    'la clave y el cuerpo se guardan antes de enviar; con 201 se borran',
    () async {
      final db = _database();
      final c = await _start(db, backend);
      await _cartWithQuote(c);
      StoredCart? duringRequest;
      backend.adapter.on('POST', SalesApi.path, (_) async {
        duringRequest = await _stored(db);
        return FakeResponse(201, saleDetailJson());
      });
      final result = await c
          .read(checkoutControllerProvider.notifier)
          .confirm(_payments);
      expect(result, isA<ConfirmSucceeded>());
      expect(duringRequest?.pending?.key, 'key-1');
      final body = _saleBodies(backend).single;
      expect(jsonDecode(duringRequest!.pending!.body), body);
      expect(duringRequest!.cart.lines.single.variantId, 'v-1');
      expect(body['expectedTotal'], '252.40');
      expect(body['payments'], [
        {'method': 'card', 'amount': '200.00', 'reference': 'AUT-123456'},
        {'method': 'cash', 'amount': '100.00'},
      ]);
      expect(body['clientCreatedAt'], matches(_instant));
      expect(body['deviceId'], isA<String>());
      expect(body.containsKey('supervisor'), isFalse);
      expect(await _stored(db), isNull);
      expect(c.read(cartControllerProvider).cart.isEmpty, isTrue);
    },
  );

  test('tras reiniciar, retryPending con 403 conserva pendiente y clave, y '
      'con supervisor reenvía la misma clave y el mismo cuerpo', () async {
    final db = _database();
    final first = await _start(db, backend);
    await _cartWithQuote(first);
    backend.adapter.on('POST', SalesApi.path, (_) => _supervisorRequired());
    final denied = await first
        .read(checkoutControllerProvider.notifier)
        .confirm(_payments);
    expect(denied, isA<ConfirmNeedsSupervisor>());
    first.dispose();

    // "Reinicio": otro contenedor sobre la misma base.
    final second = await _start(db, backend);
    final pending = second.read(cartControllerProvider).pending;
    expect(pending?.key, 'key-1');
    final again = await second
        .read(checkoutControllerProvider.notifier)
        .retryPending();
    expect(again, isA<ConfirmNeedsSupervisor>());
    expect((await _stored(db))?.pending?.key, 'key-1');

    String? cartJsonBeforeSale;
    String? pendingBodyBeforeSale;
    backend.adapter.on('POST', SalesApi.path, (_) async {
      final row = await db.select(db.posCarts).getSingle();
      cartJsonBeforeSale = row.cartJson;
      pendingBodyBeforeSale = row.pendingBody;
      return FakeResponse(201, saleDetailJson());
    });
    final sold = await second
        .read(checkoutControllerProvider.notifier)
        .retryPending(_supervisor);
    expect(sold, isA<ConfirmSucceeded>());

    expect(_saleKeys(backend), ['key-1', 'key-1', 'key-1']);
    expect(backend.keys, ['key-1']);
    final bodies = _saleBodies(backend);
    final last = Map<String, dynamic>.from(bodies.last);
    expect(last.remove('supervisor'), {'username': 'gerente', 'pin': '135790'});
    expect(bodies[0], bodies[1]);
    expect(last, bodies[0]);
    expect(pendingBodyBeforeSale, jsonEncode(bodies[0]));
    for (final text in [cartJsonBeforeSale!, pendingBodyBeforeSale!]) {
      expect(text, isNot(contains('135790')));
      expect(text, isNot(contains('supervisor')));
    }
  });

  test('un error de red conserva el pendiente; reintentar usa el mismo UUID '
      'y el mismo cuerpo', () async {
    final db = _database();
    final c = await _start(db, backend);
    await _cartWithQuote(c);
    var calls = 0;
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => ++calls == 1
          ? const FakeResponse.networkError()
          : FakeResponse(201, saleDetailJson()),
    );
    final checkout = c.read(checkoutControllerProvider.notifier);
    expect(await checkout.confirm(_payments), isA<ConfirmRetryable>());
    expect((await _stored(db))?.pending?.key, 'key-1');
    expect(await checkout.retryPending(), isA<ConfirmSucceeded>());
    expect(_saleKeys(backend), ['key-1', 'key-1']);
    final bodies = _saleBodies(backend);
    expect(bodies[0], bodies[1]);
  });

  test('un error de negocio borra el pendiente; después de cambiar el '
      'carrito el cobro lleva clave nueva', () async {
    final db = _database();
    final c = await _start(db, backend);
    await _cartWithQuote(c);
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => FakeResponse(
        400,
        errorJson(
          400,
          'invalid_payment_method',
          'La forma de pago no está disponible',
          extra: {'paymentLine': 2},
        ),
      ),
    );
    final checkout = c.read(checkoutControllerProvider.notifier);
    final rejected = await checkout.confirm(_payments);
    expect(rejected, isA<ConfirmRejected>());
    expect((rejected as ConfirmRejected).failure.paymentLine, 2);
    expect(c.read(cartControllerProvider).pending, isNull);
    expect((await _stored(db))?.pending, isNull);

    c
        .read(cartControllerProvider.notifier)
        .add(PosVariant.fromJson(posVariantJson()));
    expect(
      c.read(cartControllerProvider).cart.lines.single.quantity,
      Decimal.fromInt(2),
    );
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => FakeResponse(201, saleDetailJson()),
    );
    await checkout.quote();
    expect(await checkout.confirm(_payments), isA<ConfirmSucceeded>());
    expect(_saleKeys(backend), ['key-1', 'key-2']);
  });

  test('R3: 409 cash_session_required vuelve a consultar la sesión', () async {
    final db = _database();
    final c = await _start(db, backend);
    c.listen(currentCashSessionProvider, (_, _) {});
    await c.read(currentCashSessionProvider.future);
    await _cartWithQuote(c);
    backend.adapter.on(
      'POST',
      SalesApi.path,
      (_) => FakeResponse(
        409,
        errorJson(409, 'cash_session_required', 'No hay sesión'),
      ),
    );
    final before = backend.adapter.count('GET', cashCurrentPath);
    await c.read(checkoutControllerProvider.notifier).confirm(_payments);
    await c.read(currentCashSessionProvider.future);
    expect(backend.adapter.count('GET', cashCurrentPath), before + 1);
  });

  test('la cotización actualiza knownOnHand y stockWarning del carrito '
      'recuperado', () async {
    final db = _database();
    final first = await _start(db, backend);
    first
        .read(cartControllerProvider.notifier)
        .add(PosVariant.fromJson(posVariantJson(onHand: '24')));
    await first.read(cartControllerProvider.notifier).flush();
    first.dispose();

    final second = await _start(db, backend);
    final recovered = second.read(cartControllerProvider).cart.lines.single;
    expect(recovered.knownOnHand, Decimal.fromInt(24));
    expect(recovered.stockWarning, isNull);
    backend.adapter.on(
      'POST',
      posQuotePath,
      (_) => FakeResponse(
        200,
        quoteJson(lines: [quoteLineJson(onHand: '1', stockWarning: true)]),
      ),
    );
    await second.read(checkoutControllerProvider.notifier).quote();
    final line = second.read(cartControllerProvider).cart.lines.single;
    expect(line.knownOnHand, Decimal.one);
    expect(line.stockWarning, isTrue);
    expect(line.unitPrice, Decimal.parse('116.00'));
    await second.read(cartControllerProvider.notifier).flush();
    final stored = (await _stored(db))!.cart.lines.single;
    expect(stored.knownOnHand, Decimal.one);
    expect(stored.stockWarning, isTrue);
  });
}
