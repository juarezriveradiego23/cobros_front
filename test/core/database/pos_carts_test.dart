import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/device/device_id.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

Cart _cart() => Cart(
  lines: [
    CartLine(
      variantId: 'v-1',
      sku: 'REF-600',
      productName: 'Refresco 600 ml',
      variantName: 'Única',
      unitSymbol: 'pza',
      precision: 0,
      allowsFraction: false,
      unitPrice: Decimal.parse('18.50'),
      taxProfile: TaxProfile.iva16,
      knownOnHand: Decimal.parse('24'),
      quantity: Decimal.parse('2'),
      discount: DiscountInput(DiscountType.percent, Decimal.parse('10')),
    ),
    CartLine(
      variantId: 'v-2',
      sku: 'FRI-KG',
      productName: 'Frijol',
      variantName: 'Granel',
      unitSymbol: 'kg',
      precision: 3,
      allowsFraction: true,
      unitPrice: Decimal.parse('42.90'),
      taxProfile: TaxProfile.iva0,
      knownOnHand: Decimal.parse('-1.500'),
      stockWarning: true,
      quantity: Decimal.parse('1.250'),
    ),
  ],
  globalDiscount: DiscountInput(DiscountType.amount, Decimal.parse('5.00')),
);

/// `device_config` como lo creaba la versión 1 del esquema.
const _v1DeviceConfig =
    'CREATE TABLE IF NOT EXISTS "device_config" ("key" TEXT NOT NULL, '
    '"value" TEXT NOT NULL, "updated_at" INTEGER NOT NULL DEFAULT '
    "(CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)), "
    'PRIMARY KEY ("key"))';

void main() {
  group('con archivo temporal', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('pos_carts_test');
      file = File('${dir.path}/cobros.sqlite');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('reabrir la base conserva el carrito y el pendiente', () async {
      var db = AppDatabase(NativeDatabase(file));
      var store = PosCartStore(db);
      await store.saveCart('org-1', 'u-1', _cart());
      await store.savePending(
        'org-1',
        'u-1',
        const PendingCharge(key: 'key-1', body: '{"items":[]}'),
      );
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      store = PosCartStore(db);
      final stored = await store.load('org-1', 'u-1');
      expect(stored!.cart, _cart());
      expect(stored.cart.lines[1].quantity.toString(), '1.25');
      expect(stored.cart.lines[1].stockWarning, isTrue);
      expect(stored.pending!.key, 'key-1');
      expect(stored.pending!.body, '{"items":[]}');
      await db.close();
    });

    test('el id del dispositivo se crea una vez y sobrevive al reabrir', () async {
      var db = AppDatabase(NativeDatabase(file));
      final first = await loadDeviceId(db);
      expect(
        first,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(await loadDeviceId(db), first);
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      expect(await loadDeviceId(db), first);
      await db.close();
    });
  });

  group('en memoria', () {
    late AppDatabase db;
    late PosCartStore store;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      store = PosCartStore(db);
    });
    tearDown(() => db.close());

    test('aislamiento por organización y por usuario', () async {
      await store.saveCart('org-1', 'u-1', _cart());
      expect(await store.load('org-1', 'u-2'), isNull);
      expect(await store.load('org-2', 'u-1'), isNull);

      await store.saveCart('org-1', 'u-2', Cart.empty);
      expect((await store.load('org-1', 'u-2'))!.cart.isEmpty, isTrue);
      expect((await store.load('org-1', 'u-1'))!.cart, _cart());
    });

    test(
      'pendiente: se guarda y se borra junto; clear borra la fila',
      () async {
        await store.saveCart('org-1', 'u-1', _cart());
        await store.savePending(
          'org-1',
          'u-1',
          const PendingCharge(key: 'k', body: '{}'),
        );
        // Guardar el carrito no toca el pendiente.
        await store.saveCart('org-1', 'u-1', _cart());
        expect((await store.load('org-1', 'u-1'))!.pending!.key, 'k');

        await store.clearPending('org-1', 'u-1');
        final row = await db.select(db.posCarts).getSingle();
        expect(row.pendingKey, isNull);
        expect(row.pendingBody, isNull);
        expect((await store.load('org-1', 'u-1'))!.cart, _cart());

        await store.clear('org-1', 'u-1');
        expect(await store.load('org-1', 'u-1'), isNull);
      },
    );

    test('JSON inválido o de otra versión → carrito vacío', () async {
      for (final json in [
        'no es json',
        '{"v":2,"lines":[],"globalDiscount":null}',
        '{"v":1,"lines":[{"variantId":1}],"globalDiscount":null}',
        '[]',
      ]) {
        await db
            .into(db.posCarts)
            .insertOnConflictUpdate(
              PosCartsCompanion.insert(
                organizationId: 'org-1',
                userId: 'u-1',
                cartJson: json,
              ),
            );
        final stored = await store.load('org-1', 'u-1');
        expect(stored!.cart.isEmpty, isTrue, reason: json);
        expect(stored.cart.globalDiscount, isNull, reason: json);
      }
    });

    test('el JSON del carrito es la versión 1 con importes en texto', () {
      final json = _cart().toJson();
      expect(json['v'], 1);
      final line = (json['lines'] as List).first as Map<String, dynamic>;
      expect(line['unitPrice'], '18.50');
      expect(line['taxProfile'], 'IVA_16');
      expect(line['quantity'], '2');
      expect(line['stockWarning'], isNull);
      expect(line['discount'], {'type': 'percent', 'value': '10.00'});
      expect(json['globalDiscount'], {'type': 'amount', 'value': '5.00'});
      expect(Cart.fromJson(json), _cart());
    });
  });

  test('migración 1 → 2 conserva device_config y crea pos_carts', () async {
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(_v1DeviceConfig);
          raw.execute(
            "INSERT INTO device_config (key, value) VALUES ('device_id', 'abc')",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(db.close);

    final row = await (db.select(
      db.deviceConfig,
    )..where((t) => t.key.equals('device_id'))).getSingle();
    expect(row.value, 'abc');
    expect(await loadDeviceId(db), 'abc');

    final store = PosCartStore(db);
    await store.saveCart('org-1', 'u-1', _cart());
    expect((await store.load('org-1', 'u-1'))!.cart, _cart());

    final version = await db
        .customSelect('PRAGMA user_version')
        .map((r) => r.read<int>('user_version'))
        .getSingle();
    expect(version, 2);
  });
}
