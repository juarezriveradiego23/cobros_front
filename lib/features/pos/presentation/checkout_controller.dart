import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/device/device_id.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/pos/domain/client_instant.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/pos_providers.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

/// Resultado de cotizar al abrir el cobro.
sealed class QuoteResult {
  const QuoteResult();
}

class QuoteReady extends QuoteResult {
  const QuoteReady(this.quote, {required this.pricesChanged});

  final Quote quote;

  /// El total del servidor difiere de la vista previa del carrito.
  final bool pricesChanged;
}

class QuoteFailed extends QuoteResult {
  const QuoteFailed(this.failure);

  final SalesFailure failure;
}

/// Resultado de confirmar o reintentar un cobro (design §16.7).
sealed class ConfirmResult {
  const ConfirmResult();
}

/// 201: venta registrada; el carrito y el pendiente ya se borraron.
class ConfirmSucceeded extends ConfirmResult {
  const ConfirmSucceeded(this.sale);

  final SaleDetail sale;
}

/// Red, 5xx o `concurrent_update`: el pendiente sigue y "Reintentar"
/// reenvía la misma clave y el mismo cuerpo (paso 4).
class ConfirmRetryable extends ConfirmResult {
  const ConfirmRetryable(this.failure);

  final SalesFailure failure;
}

/// 403 de autorización: el pendiente sigue y hace falta usuario y PIN del
/// supervisor (paso 5).
class ConfirmNeedsSupervisor extends ConfirmResult {
  const ConfirmNeedsSupervisor(this.failure);

  final SalesFailure failure;
}

/// Otro error de negocio: el pendiente se borró; el siguiente cobro lleva
/// clave nueva (paso 6).
class ConfirmRejected extends ConfirmResult {
  const ConfirmRejected(this.failure);

  final SalesFailure failure;
}

/// Errores que piden (o vuelven a pedir) el supervisor.
const Set<String> supervisorErrorCodes = {
  'discount_authorization_required',
  'invalid_supervisor_credentials',
};

class CheckoutState {
  const CheckoutState({this.quote, this.busy = false});

  /// Última cotización del cobro abierto.
  final Quote? quote;
  final bool busy;
}

/// Cotiza, confirma, reintenta y descarta el cobro (design §16.7). La clave
/// y el cuerpo se guardan en Drift antes de enviar; el supervisor solo viaja
/// en la petición y nunca se guarda.
class CheckoutController extends Notifier<CheckoutState> {
  @override
  CheckoutState build() => const CheckoutState();

  CartController get _cart => ref.read(cartControllerProvider.notifier);

  /// R3: sin sesión, el POS vuelve a consultar la sesión.
  void _checkSession(SalesFailure failure) {
    if (posSessionLostCodes.contains(failure.code)) {
      ref.invalidate(currentCashSessionProvider);
    }
  }

  /// `POST /pos/quote` con el carrito actual; copia al carrito precios,
  /// existencias y advertencias. Una partida rechazada queda marcada.
  Future<QuoteResult> quote() async {
    final cart = ref.read(cartControllerProvider).cart;
    state = CheckoutState(quote: state.quote, busy: true);
    try {
      final quote = await ref.read(posApiProvider).quote(cart);
      final preview = calculateCart(cart, quote.discountLimitPercent);
      _cart.applyQuote(quote);
      state = CheckoutState(quote: quote);
      return QuoteReady(
        quote,
        pricesChanged: preview is! CalcOk || preview.total != quote.total,
      );
    } catch (e) {
      final failure = SalesFailure.from(e);
      _checkSession(failure);
      final line = failure.line;
      if (line != null) _cart.setLineError(line, failure.message);
      state = const CheckoutState();
      return QuoteFailed(failure);
    }
  }

  /// Arma el cuerpo de `POST /sales`, guarda clave y cuerpo y envía. Si ya
  /// hay un pendiente, lo reenvía tal cual ([payments] no se usa).
  Future<ConfirmResult> confirm(
    List<PaymentInput> payments, {
    SupervisorCredentials? supervisor,
  }) async {
    final existing = ref.read(cartControllerProvider).pending;
    if (existing != null) return _send(existing, supervisor);
    final quote = state.quote;
    if (quote == null) throw StateError('Cobro sin cotización');
    final cart = ref.read(cartControllerProvider).cart;
    String? deviceId;
    try {
      deviceId = await ref.read(deviceIdProvider.future);
    } catch (e) {
      debugPrint('deviceId no disponible ($e)');
    }
    final body = {
      ...cartRequestJson(cart),
      'payments': [for (final p in payments) p.toJson()],
      'expectedTotal': quote.total.toStringAsFixed(2),
      'clientCreatedAt': clientInstant(DateTime.now()),
      'deviceId': ?deviceId,
    };
    final pending = PendingCharge(
      key: ref.read(operationKeyGeneratorProvider)(),
      body: jsonEncode(body),
    );
    await _cart.savePending(pending);
    return _send(pending, supervisor);
  }

  /// Reenvía el pendiente con la misma clave y el mismo cuerpo, y con
  /// [supervisor] si se pidió (banner del POS y `SupervisorAuthDialog`).
  Future<ConfirmResult> retryPending([SupervisorCredentials? supervisor]) {
    final pending = ref.read(cartControllerProvider).pending;
    if (pending == null) throw StateError('No hay cobro pendiente');
    return _send(pending, supervisor);
  }

  /// Borra el pendiente sin enviarlo ("Descartar").
  Future<void> discardPending() => _cart.clearPending();

  Future<ConfirmResult> _send(
    PendingCharge pending,
    SupervisorCredentials? supervisor,
  ) async {
    state = CheckoutState(quote: state.quote, busy: true);
    try {
      final sale = await ref
          .read(salesApiProvider)
          .confirm(
            jsonDecode(pending.body) as Map<String, dynamic>,
            idempotencyKey: pending.key,
            supervisor: supervisor,
          );
      await _cart.completeSale();
      state = const CheckoutState();
      return ConfirmSucceeded(sale);
    } catch (e) {
      final failure = SalesFailure.from(e);
      state = CheckoutState(quote: state.quote);
      if (failure.retryable) return ConfirmRetryable(failure);
      if (supervisorErrorCodes.contains(failure.code)) {
        return ConfirmNeedsSupervisor(failure);
      }
      await _cart.clearPending();
      _checkSession(failure);
      final serverQuote = failure.details['quote'];
      if (failure.code == 'total_mismatch' && serverQuote is Map) {
        final quote = Quote.fromJson(serverQuote.cast<String, dynamic>());
        _cart.applyQuote(quote);
        state = CheckoutState(quote: quote);
      }
      final line = failure.line;
      if (line != null) _cart.setLineError(line, failure.message);
      return ConfirmRejected(failure);
    }
  }
}

final checkoutControllerProvider =
    NotifierProvider<CheckoutController, CheckoutState>(CheckoutController.new);
