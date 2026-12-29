import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';

/// Subtotal, descuentos, desglose de IVA por tasa y total de la vista previa
/// (precios con IVA incluido).
class TotalsView extends StatelessWidget {
  const TotalsView({super.key, required this.result});

  final CalcResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = this.result;
    if (result is CalcFailed) {
      return Text(
        result.message,
        key: const Key('pos-calc-error'),
        style: TextStyle(color: theme.colorScheme.error),
      );
    }
    final ok = result as CalcOk;
    Widget row(String label, String value, {Key? key, TextStyle? style}) => Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, key: key, style: style),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row('Subtotal', formatMxn(ok.subtotal), key: const Key('pos-subtotal')),
        if (ok.discountTotal > Decimal.zero)
          row(
            'Descuentos',
            '-${formatMxn(ok.discountTotal)}',
            key: const Key('pos-discounts'),
          ),
        Text('Precios con IVA incluido', style: theme.textTheme.bodySmall),
        for (final d in ok.taxDetails)
          row(
            '${d.taxProfile.label}: base ${formatMxn(d.base)}',
            d.taxProfile == TaxProfile.exento ? '' : 'IVA ${formatMxn(d.tax)}',
            style: theme.textTheme.bodySmall,
          ),
        const Divider(),
        row(
          'Total',
          formatMxn(ok.total),
          key: const Key('pos-total'),
          style: theme.textTheme.titleLarge,
        ),
      ],
    );
  }
}
