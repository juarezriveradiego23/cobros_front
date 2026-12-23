import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';

/// "Base $86.12 · IVA 16 % $13.78 · Total $99.90". Con [price] calcula el
/// desglose en vivo (misma regla que la API); con [PriceBreakdownView.server]
/// muestra el que devolvió la API.
class PriceBreakdownView extends StatelessWidget {
  const PriceBreakdownView({
    super.key,
    required String this.price,
    required TaxProfile this.profile,
  }) : current = null;

  const PriceBreakdownView.server(CurrentPrice this.current, {super.key})
    : price = null,
      profile = null;

  final String? price;
  final TaxProfile? profile;
  final CurrentPrice? current;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final Decimal total;
    final Decimal base;
    final Decimal tax;
    final TaxProfile taxProfile;
    final server = current;
    if (server != null) {
      total = server.price;
      base = server.base;
      tax = server.tax;
      taxProfile = server.taxProfile;
    } else {
      final amount = parseMoneyInput(price!);
      if (amount == null) {
        return Text(
          'Precio inválido',
          key: const Key('breakdown-invalid'),
          style: style?.copyWith(color: Theme.of(context).colorScheme.error),
        );
      }
      final breakdown = computeBreakdown(amount, profile!);
      total = amount;
      base = breakdown.base;
      tax = breakdown.tax;
      taxProfile = profile!;
    }
    const separator = Text(' · ');
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Base ${formatMxn(base)}',
          key: const Key('breakdown-base'),
          style: style,
        ),
        separator,
        Text(
          '${taxProfile.label} ${formatMxn(tax)}',
          key: const Key('breakdown-tax'),
          style: style,
        ),
        separator,
        Text(
          'Total ${formatMxn(total)}',
          key: const Key('breakdown-total'),
          style: style?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
