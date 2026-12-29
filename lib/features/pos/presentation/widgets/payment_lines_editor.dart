import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';

/// Pago en captura: forma, importe y referencia (tarjeta y transferencia).
class PaymentDraft {
  PaymentDraft(this.method, {String amount = ''})
    : amount = TextEditingController(text: amount),
      reference = TextEditingController();

  final PaymentMethod method;
  final TextEditingController amount;
  final TextEditingController reference;

  Decimal? get parsedAmount => parseMoneyInput(amount.text);

  /// El pago para las reglas y la API; `null` si el importe no es válido.
  PaymentInput? toInput() {
    final value = parsedAmount;
    if (value == null) return null;
    final ref = reference.text.trim();
    return PaymentInput(
      method,
      value,
      reference: method == PaymentMethod.cash || ref.isEmpty ? null : ref,
    );
  }

  void dispose() {
    amount.dispose();
    reference.dispose();
  }
}

/// Líneas de pago del cobro: agregar Efectivo (una vez), Tarjeta o
/// Transferencia hasta [maxPayments]; referencia obligatoria con el aviso de
/// no capturar la tarjeta. [errors] va junto a cada línea (1-based).
class PaymentLinesEditor extends StatelessWidget {
  const PaymentLinesEditor({
    super.key,
    required this.drafts,
    required this.methods,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
    this.errors = const {},
    this.enabled = true,
  });

  final List<PaymentDraft> drafts;

  /// Formas de pago activas.
  final List<PaymentMethod> methods;
  final ValueChanged<PaymentMethod> onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onChanged;
  final Map<int, String> errors;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasCash = drafts.any((d) => d.method == PaymentMethod.cash);
    final full = drafts.length >= maxPayments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, d) in drafts.indexed)
          Padding(
            key: Key('payment-$i'),
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(d.method.label),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: Key('payment-$i-amount'),
                        controller: d.amount,
                        enabled: enabled,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: d.method == PaymentMethod.cash
                              ? 'Recibido'
                              : 'Importe',
                          prefixText: r'$ ',
                          errorText:
                              d.amount.text.isNotEmpty && d.parsedAmount == null
                              ? moneyInputHint
                              : null,
                          errorMaxLines: 2,
                        ),
                        onChanged: (_) => onChanged(),
                      ),
                    ),
                    if (d.method != PaymentMethod.cash) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: Key('payment-$i-reference'),
                          controller: d.reference,
                          enabled: enabled,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: d.method == PaymentMethod.card
                                ? 'Autorización'
                                : 'Referencia',
                            helperText: cardNumberWarning,
                          ),
                          onChanged: (_) => onChanged(),
                        ),
                      ),
                    ],
                    IconButton(
                      key: Key('payment-$i-remove'),
                      tooltip: 'Quitar pago',
                      icon: const Icon(Icons.close),
                      onPressed: enabled && drafts.length > 1
                          ? () => onRemove(i)
                          : null,
                    ),
                  ],
                ),
                if (errors[i + 1] case final error?)
                  Text(
                    error,
                    key: Key('payment-$i-error'),
                    style: TextStyle(color: colors.error),
                  ),
              ],
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final m in methods)
              if (m != PaymentMethod.cash || !hasCash)
                OutlinedButton.icon(
                  key: Key('payment-add-${m.apiValue}'),
                  onPressed: enabled && !full ? () => onAdd(m) : null,
                  icon: const Icon(Icons.add),
                  label: Text(m.label),
                ),
          ],
        ),
      ],
    );
  }
}
