import 'dart:convert';

import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// [PosCartStore] en memoria para pruebas de widgets (Drift necesita
/// `runAsync` en el reloj falso). Guarda el JSON como lo haría la tabla.
class MemoryPosCartStore implements PosCartStore {
  MemoryPosCartStore([this.row]);

  ({String cartJson, String? pendingKey, String? pendingBody})? row;

  /// Guarda un pendiente de antemano (cobro de una sesión anterior).
  void seedPending(Cart cart, PendingCharge pending) => row = (
    cartJson: jsonEncode(cart.toJson()),
    pendingKey: pending.key,
    pendingBody: pending.body,
  );

  @override
  Future<StoredCart?> load(String organizationId, String userId) async {
    final r = row;
    if (r == null) return null;
    final key = r.pendingKey;
    final body = r.pendingBody;
    return StoredCart(
      cart: Cart.fromJson(jsonDecode(r.cartJson) as Map<String, dynamic>),
      pending: key != null && body != null
          ? PendingCharge(key: key, body: body)
          : null,
    );
  }

  @override
  Future<void> saveCart(String organizationId, String userId, Cart cart) async {
    row = (
      cartJson: jsonEncode(cart.toJson()),
      pendingKey: row?.pendingKey,
      pendingBody: row?.pendingBody,
    );
  }

  @override
  Future<void> savePending(
    String organizationId,
    String userId,
    PendingCharge pending,
  ) async {
    row = (
      cartJson: row?.cartJson ?? jsonEncode(Cart.empty.toJson()),
      pendingKey: pending.key,
      pendingBody: pending.body,
    );
  }

  @override
  Future<void> clearPending(String organizationId, String userId) async {
    final r = row;
    if (r != null) {
      row = (cartJson: r.cartJson, pendingKey: null, pendingBody: null);
    }
  }

  @override
  Future<void> clear(String organizationId, String userId) async => row = null;
}
