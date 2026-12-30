import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/purchases/domain/due_date.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';

/// Condición por defecto de una recepción: crédito con los días del
/// proveedor si tiene; si no, contado.
PaymentTerms defaultPaymentTerms(int supplierCreditDays) =>
    supplierCreditDays > 0 ? PaymentTerms.credit : PaymentTerms.cash;

/// Problema de los días de crédito de una recepción (1 a 365).
String? creditDaysInputProblem(String text) {
  final days = int.tryParse(text.trim());
  return days == null || days < 1 || days > creditDaysMax
      ? 'De 1 a $creditDaysMax días'
      : null;
}

/// Vencimiento (`YYYY-MM-DD`) con crédito y días válidos; si no, `null`.
String? receiptDueDate({
  required PaymentTerms terms,
  required String creditDays,
  required String? invoiceDate,
  required String receivedOn,
}) {
  if (terms != PaymentTerms.credit) return null;
  if (creditDaysInputProblem(creditDays) != null) return null;
  return dueDate(
    invoiceDate: invoiceDate,
    receivedOn: receivedOn,
    creditDays: int.parse(creditDays.trim()),
  );
}

/// Contado o crédito, los días (precargados del proveedor) y el vencimiento
/// calculado en vivo ([due], de [receiptDueDate]).
class PaymentTermsFields extends StatelessWidget {
  const PaymentTermsFields({
    super.key,
    required this.terms,
    required this.creditDays,
    required this.onTermsChanged,
    required this.onChanged,
    this.due,
    this.enabled = true,
  });

  final PaymentTerms terms;
  final TextEditingController creditDays;
  final ValueChanged<PaymentTerms> onTermsChanged;
  final VoidCallback onChanged;
  final String? due;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final due = this.due;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<PaymentTerms>(
          key: const Key('payment-terms'),
          segments: [
            for (final t in PaymentTerms.values)
              ButtonSegment(value: t, label: Text(t.label)),
          ],
          selected: {terms},
          onSelectionChanged: enabled
              ? (selection) => onTermsChanged(selection.first)
              : null,
        ),
        if (terms == PaymentTerms.credit)
          SizedBox(
            width: 200,
            child: TextFormField(
              key: const Key('payment-credit-days'),
              controller: creditDays,
              enabled: enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              autovalidateMode: AutovalidateMode.always,
              decoration: const InputDecoration(labelText: 'Días de crédito'),
              validator: (v) => creditDaysInputProblem(v ?? ''),
              onChanged: (_) => onChanged(),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          terms == PaymentTerms.cash
              ? 'Contado: sin vencimiento'
              : due == null
              ? 'Vence: —'
              : 'Vence ${formatDayText(due)}',
          key: const Key('payment-due-date'),
        ),
      ],
    );
  }
}
