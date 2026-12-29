import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/checkout_controller.dart';
import 'package:cobros_front/features/pos/presentation/widgets/payment_lines_editor.dart';
import 'package:cobros_front/features/pos/presentation/widgets/quick_cash_buttons.dart';
import 'package:cobros_front/features/pos/presentation/widgets/supervisor_fields.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Cómo terminó el cobro.
sealed class CheckoutOutcome {
  const CheckoutOutcome();
}

class CheckoutDone extends CheckoutOutcome {
  const CheckoutDone(this.sale);

  final SaleDetail sale;
}

/// Cerrado sin venta; [message] se muestra en el POS (error de la
/// cotización o del cobro que regresa al carrito).
class CheckoutClosed extends CheckoutOutcome {
  const CheckoutClosed([this.message]);

  final String? message;
}

/// Cobro (`Dialog.fullscreen`, design §16.6, §16.7): cotiza al abrir, pagos
/// combinados con montos rápidos, faltante y cambio en vivo, supervisor si
/// la cotización lo pide y "Confirmar cobro".
class CheckoutDialog extends ConsumerStatefulWidget {
  const CheckoutDialog({super.key, required this.methods});

  /// Formas de pago activas.
  final List<PaymentMethod> methods;

  static Future<CheckoutOutcome> show(
    BuildContext context, {
    required List<PaymentMethod> methods,
  }) async {
    final outcome = await showDialog<CheckoutOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CheckoutDialog(methods: methods),
    );
    return outcome ?? const CheckoutClosed();
  }

  @override
  ConsumerState<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends ConsumerState<CheckoutDialog> {
  final List<PaymentDraft> _drafts = [];
  final _supervisorUser = TextEditingController();
  final _supervisorPin = TextEditingController();
  Quote? _quote;
  bool _pricesChanged = false;
  bool _sending = false;
  bool _needsSupervisor = false;
  String? _supervisorError;
  String? _error;

  /// Errores del servidor por pago (R6), 1-based.
  Map<int, String> _paymentErrors = const {};

  @override
  void initState() {
    super.initState();
    _drafts.add(
      PaymentDraft(
        widget.methods.contains(PaymentMethod.cash) || widget.methods.isEmpty
            ? PaymentMethod.cash
            : widget.methods.first,
      ),
    );
    // Después del primer cuadro: cotizar cambia el estado de los providers.
    Future.microtask(_loadQuote);
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _supervisorUser.dispose();
    _supervisorPin.dispose();
    super.dispose();
  }

  Future<void> _loadQuote() async {
    final result = await ref.read(checkoutControllerProvider.notifier).quote();
    if (!mounted) return;
    switch (result) {
      case QuoteReady(:final quote, :final pricesChanged):
        setState(() {
          _quote = quote;
          _pricesChanged = pricesChanged;
          _needsSupervisor = quote.requiresAuthorization;
        });
      case QuoteFailed(:final failure):
        Navigator.of(context).pop(CheckoutClosed(failure.message));
    }
  }

  List<PaymentInput?> get _inputs => [for (final d in _drafts) d.toInput()];

  void _changed() => setState(() => _paymentErrors = const {});

  void _add(PaymentMethod method) => setState(() {
    _drafts.add(PaymentDraft(method));
    _paymentErrors = const {};
  });

  void _remove(int index) => setState(() {
    _drafts.removeAt(index).dispose();
    _paymentErrors = const {};
  });

  /// Monto rápido: lo pone en el efectivo (lo agrega si no hay).
  void _quickCash(Decimal amount) => setState(() {
    var cash = _drafts.where((d) => d.method == PaymentMethod.cash).firstOrNull;
    if (cash == null) {
      cash = PaymentDraft(PaymentMethod.cash);
      _drafts.add(cash);
    }
    cash.amount.text = amount.toStringAsFixed(2);
    _paymentErrors = const {};
  });

  Future<void> _confirm(List<PaymentInput> payments) async {
    final navigator = Navigator.of(context);
    final supervisor = _needsSupervisor
        ? supervisorFrom(_supervisorUser.text, _supervisorPin.text)
        : null;
    setState(() {
      _sending = true;
      _error = null;
      _supervisorError = null;
    });
    final result = await ref
        .read(checkoutControllerProvider.notifier)
        .confirm(payments, supervisor: supervisor);
    if (!mounted) return;
    switch (result) {
      case ConfirmSucceeded(:final sale):
        navigator.pop(CheckoutDone(sale));
      case ConfirmRetryable(:final failure):
        setState(() {
          _sending = false;
          _error = failure.message;
        });
      case ConfirmNeedsSupervisor(:final failure):
        _supervisorPin.clear();
        setState(() {
          _sending = false;
          _needsSupervisor = true;
          _supervisorError = failure.message;
        });
      case ConfirmRejected(:final failure):
        final paymentLine = failure.paymentLine;
        if (paymentLine == null) {
          navigator.pop(CheckoutClosed(failure.message));
          return;
        }
        // R6: el cobro sigue abierto con los pagos y el error junto al pago.
        setState(() {
          _sending = false;
          _paymentErrors = {paymentLine: failure.message};
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quote = _quote;
    final pending = ref.watch(cartControllerProvider.select((s) => s.pending));
    final locked = pending != null || _sending;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cobrar'),
          leading: IconButton(
            key: const Key('checkout-cancel'),
            tooltip: 'Volver al carrito',
            icon: const Icon(Icons.close),
            onPressed: _sending
                ? null
                : () => Navigator.of(context).pop(const CheckoutClosed()),
          ),
        ),
        body: quote == null
            ? const Center(child: CircularProgressIndicator())
            : _body(theme, quote, locked, pending != null),
      ),
    );
  }

  Widget _body(ThemeData theme, Quote quote, bool locked, bool hasPending) {
    final inputs = _inputs;
    final complete = inputs.every((p) => p != null);
    final payments = [for (final p in inputs) ?p];
    final shape = complete ? validatePaymentShape(payments) : null;
    final applied = complete && shape == null
        ? applyPayments(quote.total, payments)
        : null;
    final nonCash = payments
        .where((p) => p.method != PaymentMethod.cash)
        .fold(Decimal.zero, (sum, p) => sum + p.amount);
    final supervisorReady =
        !_needsSupervisor ||
        supervisorFrom(_supervisorUser.text, _supervisorPin.text) != null;
    final canConfirm =
        !_sending &&
        supervisorReady &&
        (hasPending || applied is PaymentsApplied);
    final errors = {..._paymentErrors};
    final shapeLine = shape?.paymentLine;
    if (shape != null && shapeLine != null) errors[shapeLine] = shape.message;
    final error = _error;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Total ${formatMxn(quote.total)}',
          key: const Key('checkout-total'),
          style: theme.textTheme.headlineMedium,
        ),
        if (_pricesChanged)
          Text(
            'Los precios cambiaron; revisa el total',
            key: const Key('checkout-prices-changed'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 16),
        PaymentLinesEditor(
          drafts: _drafts,
          methods: widget.methods,
          errors: errors,
          enabled: !locked,
          onAdd: _add,
          onRemove: _remove,
          onChanged: _changed,
        ),
        const SizedBox(height: 12),
        if (widget.methods.contains(PaymentMethod.cash))
          QuickCashButtons(
            remaining: quote.total - nonCash,
            enabled: !locked,
            onSelected: _quickCash,
          ),
        const SizedBox(height: 16),
        if (shape != null && shape.paymentLine == null)
          Text(shape.message, style: TextStyle(color: theme.colorScheme.error)),
        if (applied case PaymentsApplied(:final change))
          Text(
            'Cambio ${formatMxn(change)}',
            key: const Key('checkout-change'),
            style: theme.textTheme.headlineSmall,
          )
        else if (applied != null)
          Text(
            applyPaymentsMessage(applied)!,
            key: const Key('checkout-missing'),
            style: theme.textTheme.titleMedium,
          ),
        if (_needsSupervisor) ...[
          const SizedBox(height: 16),
          SupervisorFields(
            username: _supervisorUser,
            pin: _supervisorPin,
            pinError: _supervisorError,
            enabled: !_sending,
            title:
                'El descuento supera el límite de '
                '${quote.discountLimitPercent.toStringAsFixed(2)} %; autoriza '
                'un supervisor',
            onChanged: () => setState(() {}),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error,
            key: const Key('checkout-error'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        if (_sending) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            key: const Key('checkout-confirm'),
            onPressed: canConfirm ? () => _confirm(payments) : null,
            icon: const Icon(Icons.check),
            label: Text(error == null ? 'Confirmar cobro' : 'Reintentar'),
          ),
        ),
      ],
    );
  }
}
