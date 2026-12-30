import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart'
    show taxDetailText;

/// Subtotal, descuento (si hay), una fila por tasa, IVA y total de una orden
/// o recepción: en vivo con [PurchaseTotalsView.fromCalc] o los del servidor
/// con [PurchaseTotalsView.fromTotals]. Claves `<keyPrefix>-subtotal`,
/// `-discount`, `-tax-<i>`, `-tax-total` y `-total`.
class PurchaseTotalsView extends StatelessWidget {
  const PurchaseTotalsView({
    super.key,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.taxDetails,
    this.keyPrefix = 'purchase-totals',
  });

  factory PurchaseTotalsView.fromCalc(
    PurchaseCalcOk calc, {
    Key? key,
    String keyPrefix = 'purchase-totals',
  }) => PurchaseTotalsView(
    key: key,
    keyPrefix: keyPrefix,
    subtotal: calc.subtotal,
    discountTotal: calc.discountTotal,
    taxTotal: calc.taxTotal,
    total: calc.total,
    taxDetails: [
      for (final t in calc.taxDetails)
        TaxDetail(
          taxProfile: t.taxProfile,
          taxRate: t.taxRate,
          baseAmount: t.base,
          taxAmount: t.tax,
        ),
    ],
  );

  factory PurchaseTotalsView.fromTotals(
    PurchaseTotals totals, {
    Key? key,
    String keyPrefix = 'purchase-totals',
  }) => PurchaseTotalsView(
    key: key,
    keyPrefix: keyPrefix,
    subtotal: totals.subtotal,
    discountTotal: totals.discountTotal,
    taxTotal: totals.taxTotal,
    total: totals.total,
    taxDetails: [
      for (final t in totals.taxDetails)
        TaxDetail(
          taxProfile: t.taxProfile,
          taxRate: t.taxRate,
          baseAmount: t.base,
          taxAmount: t.tax,
        ),
    ],
  );

  final Decimal subtotal;
  final Decimal discountTotal;
  final Decimal taxTotal;
  final Decimal total;
  final List<TaxDetail> taxDetails;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          'Subtotal ${formatMxn(subtotal)}',
          key: Key('$keyPrefix-subtotal'),
        ),
        if (discountTotal > Decimal.zero)
          Text(
            'Descuento -${formatMxn(discountTotal)}',
            key: Key('$keyPrefix-discount'),
          ),
        for (final (i, t) in taxDetails.indexed)
          Text(taxDetailText(t), key: Key('$keyPrefix-tax-$i')),
        Text('IVA ${formatMxn(taxTotal)}', key: Key('$keyPrefix-tax-total')),
        Text(
          'Total ${formatMxn(total)}',
          key: Key('$keyPrefix-total'),
          style: theme.textTheme.titleMedium,
        ),
      ],
    );
  }
}
