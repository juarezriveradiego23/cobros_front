import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// Cobro enviado (o por enviar) que todavía no tiene respuesta definitiva:
/// su `Idempotency-Key` y el cuerpo exacto de `POST /sales`, sin supervisor.
class PendingCharge {
  const PendingCharge({required this.key, required this.body});

  final String key;

  /// JSON del cuerpo, tal como se envía.
  final String body;
}

/// Lo guardado para una organización y un usuario.
class StoredCart {
  const StoredCart({required this.cart, this.pending});

  final Cart cart;
  final PendingCharge? pending;
}

/// Lectura y escritura de `pos_carts` (design §16.3). Una fila por
/// organización y usuario: otro usuario del mismo dispositivo no ve el
/// carrito, y sobrevive al cierre de sesión del mismo usuario.
class PosCartStore {
  PosCartStore(this._db);

  final AppDatabase _db;

  SimpleSelectStatement<$PosCartsTable, PosCartRow> _row(
    String organizationId,
    String userId,
  ) => _db.select(_db.posCarts)
    ..where(
      (t) => t.organizationId.equals(organizationId) & t.userId.equals(userId),
    );

  /// `null` si no hay fila. Un carrito con otra versión o JSON inválido se
  /// descarta (carrito vacío); el pendiente se conserva.
  Future<StoredCart?> load(String organizationId, String userId) async {
    final row = await _row(organizationId, userId).getSingleOrNull();
    if (row == null) return null;
    final key = row.pendingKey;
    final body = row.pendingBody;
    return StoredCart(
      cart: _decode(row.cartJson),
      pending: key != null && body != null
          ? PendingCharge(key: key, body: body)
          : null,
    );
  }

  static Cart _decode(String text) {
    try {
      return Cart.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('pos_carts: carrito descartado ($e)');
      return Cart.empty;
    }
  }

  /// Guarda el carrito sin tocar el pendiente.
  Future<void> saveCart(String organizationId, String userId, Cart cart) {
    final json = jsonEncode(cart.toJson());
    return _db
        .into(_db.posCarts)
        .insert(
          PosCartsCompanion.insert(
            organizationId: organizationId,
            userId: userId,
            cartJson: json,
          ),
          onConflict: DoUpdate(
            (_) => PosCartsCompanion(
              cartJson: Value(json),
              updatedAt: Value(DateTime.now()),
            ),
          ),
        );
  }

  /// Guarda la clave y el cuerpo juntos (antes de enviar el cobro).
  Future<void> savePending(
    String organizationId,
    String userId,
    PendingCharge pending,
  ) => _db
      .into(_db.posCarts)
      .insert(
        PosCartsCompanion.insert(
          organizationId: organizationId,
          userId: userId,
          cartJson: jsonEncode(Cart.empty.toJson()),
          pendingKey: Value(pending.key),
          pendingBody: Value(pending.body),
        ),
        onConflict: DoUpdate(
          (_) => PosCartsCompanion(
            pendingKey: Value(pending.key),
            pendingBody: Value(pending.body),
            updatedAt: Value(DateTime.now()),
          ),
        ),
      );

  /// Borra la clave y el cuerpo juntos; el carrito queda.
  Future<void> clearPending(String organizationId, String userId) =>
      (_db.update(_db.posCarts)..where(
            (t) =>
                t.organizationId.equals(organizationId) &
                t.userId.equals(userId),
          ))
          .write(
            PosCartsCompanion(
              pendingKey: const Value(null),
              pendingBody: const Value(null),
              updatedAt: Value(DateTime.now()),
            ),
          );

  /// Borra la fila (carrito y pendiente).
  Future<void> clear(String organizationId, String userId) =>
      (_db.delete(_db.posCarts)..where(
            (t) =>
                t.organizationId.equals(organizationId) &
                t.userId.equals(userId),
          ))
          .go();
}

final posCartStoreProvider = Provider<PosCartStore>(
  (ref) => PosCartStore(ref.watch(appDatabaseProvider)),
);
