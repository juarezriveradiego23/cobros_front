import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';

/// Carrito del POS, el cobro pendiente y los errores por partida.
class CartState {
  const CartState({
    this.cart = Cart.empty,
    this.loaded = false,
    this.pending,
    this.lineErrors = const {},
  });

  final Cart cart;

  /// Ya se leyó lo guardado en Drift.
  final bool loaded;

  /// Cobro enviado sin respuesta definitiva: mientras exista, el carrito es
  /// de solo lectura (design §16.7 paso 7).
  final PendingCharge? pending;

  /// Mensaje por partida (1-based) del último error del servidor.
  final Map<int, String> lineErrors;

  bool get locked => pending != null;

  CartState copyWith({
    Cart? cart,
    bool? loaded,
    PendingCharge? Function()? pending,
    Map<int, String>? lineErrors,
  }) => CartState(
    cart: cart ?? this.cart,
    loaded: loaded ?? this.loaded,
    pending: pending == null ? this.pending : pending(),
    lineErrors: lineErrors ?? this.lineErrors,
  );
}

/// Carrito persistido por organización y usuario (design §16.3, §16.4): se
/// carga de Drift al iniciar y se guarda con un debounce de 300 ms. El
/// pendiente se escribe al momento, siempre junto con el carrito.
class CartController extends Notifier<CartState> {
  static const Duration saveDelay = Duration(milliseconds: 300);

  Timer? _saveTimer;

  /// Carrito con un guardado programado (no se lee `state` al desechar).
  Cart? _dirty;
  ({String org, String user})? _owner;

  PosCartStore get _store => ref.read(posCartStoreProvider);

  @override
  CartState build() {
    final owner = ref.watch(
      currentUserProvider.select(
        (u) => u == null ? null : (org: u.organization.id, user: u.id),
      ),
    );
    ref.onDispose(_flushNow);
    _owner = owner;
    if (owner != null) unawaited(_load(owner));
    return const CartState();
  }

  Future<void> _load(({String org, String user}) owner) async {
    final stored = await _store.load(owner.org, owner.user);
    if (!ref.mounted || _owner != owner) return;
    state = CartState(
      cart: stored?.cart ?? Cart.empty,
      loaded: true,
      pending: stored?.pending,
    );
  }

  /// Guarda ya el carrito si hay un guardado programado.
  void _flushNow() {
    final timer = _saveTimer;
    final owner = _owner;
    final cart = _dirty;
    _saveTimer = null;
    _dirty = null;
    if (timer == null || !timer.isActive || owner == null || cart == null) {
      return;
    }
    timer.cancel();
    unawaited(_store.saveCart(owner.org, owner.user, cart));
  }

  /// Espera a que el carrito quede guardado.
  Future<void> flush() async {
    final owner = _owner;
    _saveTimer?.cancel();
    _saveTimer = null;
    _dirty = null;
    if (owner != null) {
      await _store.saveCart(owner.org, owner.user, state.cart);
    }
  }

  void _scheduleSave() {
    final owner = _owner;
    if (owner == null) return;
    _saveTimer?.cancel();
    final cart = _dirty = state.cart;
    _saveTimer = Timer(saveDelay, () {
      _saveTimer = null;
      _dirty = null;
      unawaited(
        _store.saveCart(owner.org, owner.user, cart).catchError((Object e) {
          debugPrint('pos_carts: no se pudo guardar ($e)');
        }),
      );
    });
  }

  /// Cambia el carrito (si no hay cobro pendiente) y limpia los errores.
  void _update(Cart cart) {
    if (state.locked) return;
    state = state.copyWith(cart: cart, lineErrors: const {});
    _scheduleSave();
  }

  List<CartLine> get _lines => [...state.cart.lines];

  /// Agrega 1 de [variant] (o suma 1 si ya está). `false` si no se puede
  /// vender (sin precio) o hay un cobro pendiente.
  bool add(PosVariant variant) {
    if (!variant.sellable || state.locked) return false;
    final lines = _lines;
    final index = lines.indexWhere((l) => l.variantId == variant.variantId);
    if (index < 0) {
      lines.add(variant.toCartLine(Decimal.one));
    } else {
      final line = lines[index];
      lines[index] = line.copyWith(
        quantity: line.quantity + Decimal.one,
        knownOnHand: variant.onHand,
        stockWarning: () => null,
      );
    }
    _update(Cart(lines: lines, globalDiscount: state.cart.globalDiscount));
    return true;
  }

  /// Cambia la cantidad de la partida [index] (la advertencia de existencia
  /// vuelve a calcularse en la app hasta la siguiente cotización).
  void setQuantity(int index, Decimal quantity) {
    if (quantity <= Decimal.zero) return;
    final lines = _lines;
    lines[index] = lines[index].copyWith(
      quantity: quantity,
      stockWarning: () => null,
    );
    _update(Cart(lines: lines, globalDiscount: state.cart.globalDiscount));
  }

  void setLineDiscount(int index, DiscountInput? discount) {
    final lines = _lines;
    lines[index] = lines[index].copyWith(discount: () => discount);
    _update(Cart(lines: lines, globalDiscount: state.cart.globalDiscount));
  }

  void setGlobalDiscount(DiscountInput? discount) =>
      _update(Cart(lines: state.cart.lines, globalDiscount: discount));

  void remove(int index) {
    final lines = _lines..removeAt(index);
    _update(
      Cart(
        lines: lines,
        globalDiscount: lines.isEmpty ? null : state.cart.globalDiscount,
      ),
    );
  }

  void clear() => _update(Cart.empty);

  /// Copia de la cotización el precio, el perfil, la existencia y la
  /// advertencia de cada partida, y guarda.
  void applyQuote(Quote quote) {
    final lines = _lines;
    for (final q in quote.lines) {
      final index = q.line - 1;
      if (index < 0 || index >= lines.length) continue;
      final line = lines[index];
      if (line.variantId != q.variantId) continue;
      lines[index] = line.copyWith(
        unitPrice: q.unitPrice,
        taxProfile: q.taxProfile,
        knownOnHand: q.onHand,
        stockWarning: () => q.stockWarning,
      );
    }
    state = state.copyWith(
      cart: Cart(lines: lines, globalDiscount: state.cart.globalDiscount),
    );
    _scheduleSave();
  }

  /// Marca el error de la partida [line] (1-based).
  void setLineError(int line, String message) =>
      state = state.copyWith(lineErrors: {line: message});

  /// Guarda el carrito y, junto con él, el cobro pendiente.
  Future<void> savePending(PendingCharge pending) async {
    final owner = _owner;
    if (owner == null) throw StateError('Sin sesión');
    await flush();
    await _store.savePending(owner.org, owner.user, pending);
    state = state.copyWith(pending: () => pending);
  }

  /// Borra el pendiente (el carrito queda).
  Future<void> clearPending() async {
    final owner = _owner;
    if (owner != null) await _store.clearPending(owner.org, owner.user);
    state = state.copyWith(pending: () => null);
  }

  /// Venta registrada: borra el carrito y el pendiente.
  Future<void> completeSale() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    _dirty = null;
    final owner = _owner;
    if (owner != null) await _store.clear(owner.org, owner.user);
    state = state.copyWith(
      cart: Cart.empty,
      pending: () => null,
      lineErrors: const {},
    );
  }
}

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);
