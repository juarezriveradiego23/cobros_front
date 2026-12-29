import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';

/// "Exacto" y hasta 4 montos rápidos de efectivo para lo que falta cubrir
/// con efectivo (RF-76): 252.40 → Exacto, 260, 300, 400, 500.
class QuickCashButtons extends StatelessWidget {
  const QuickCashButtons({
    super.key,
    required this.remaining,
    required this.onSelected,
    this.enabled = true,
  });

  /// Total menos los pagos que no son efectivo.
  final Decimal remaining;
  final ValueChanged<Decimal> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (remaining <= Decimal.zero) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ActionChip(
          key: const Key('quick-cash-exact'),
          label: Text('Exacto ${formatMxn(remaining)}'),
          onPressed: enabled ? () => onSelected(remaining) : null,
        ),
        for (final amount in quickCashAmounts(remaining))
          ActionChip(
            key: Key('quick-cash-${amount.toStringAsFixed(2)}'),
            label: Text(formatMxn(amount)),
            onPressed: enabled ? () => onSelected(amount) : null,
          ),
      ],
    );
  }
}
