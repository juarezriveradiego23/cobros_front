import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/widgets/discount_dialog.dart';

/// "Sin existencia registrada" con `allowNegativeStock`; si no, "Existencia
/// insuficiente".
String stockWarningText(bool allowNegativeStock) => allowNegativeStock
    ? 'Sin existencia registrada'
    : 'Existencia insuficiente';

/// Partida del carrito: +/− (enteras) o cantidad con teclado
/// (fraccionarias), descuento, quitar y avisos (existencia, autorización y
/// el error del servidor).
class CartLineTile extends ConsumerWidget {
  const CartLineTile({
    super.key,
    required this.index,
    required this.line,
    required this.allowNegativeStock,
    required this.canAuthorizeDiscount,
    this.calc,
    this.error,
    this.readOnly = false,
  });

  final int index;
  final CartLine line;
  final CalcLine? calc;
  final bool allowNegativeStock;
  final bool canAuthorizeDiscount;
  final String? error;
  final bool readOnly;

  String _quantityText() =>
      formatQuantity(line.quantity, line.precision, symbol: line.unitSymbol);

  Future<void> _editQuantity(BuildContext context, WidgetRef ref) async {
    final quantity = await showDialog<Decimal>(
      context: context,
      builder: (_) => _QuantityDialog(line: line),
    );
    if (quantity != null) {
      ref.read(cartControllerProvider.notifier).setQuantity(index, quantity);
    }
  }

  Future<void> _discount(BuildContext context, WidgetRef ref) async {
    final choice = await DiscountDialog.show(
      context,
      title: 'Descuento de la partida',
      current: line.discount,
    );
    if (choice != null) {
      ref
          .read(cartControllerProvider.notifier)
          .setLineDiscount(index, choice.discount);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final cart = ref.read(cartControllerProvider.notifier);
    final calc = this.calc;
    final error = this.error;
    final discount = line.discount;
    final fractional = line.allowsFraction && line.precision > 0;
    final prefix = 'cart-line-$index';
    final needsAuthorization =
        (calc?.exceedsLimit ?? false) && !canAuthorizeDiscount;
    return ListTile(
      key: Key(prefix),
      title: Text(
        line.variantName == 'Única' || line.variantName.isEmpty
            ? line.productName
            : '${line.productName} · ${line.variantName}',
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${line.sku} · ${formatMxn(line.unitPrice)} c/u'
            '${discount == null ? '' : ' · Descuento ${discount.type == DiscountType.percent ? '${discount.value.toStringAsFixed(2)} %' : formatMxn(discount.value)}'}',
          ),
          if (line.exceedsStock)
            Text(
              stockWarningText(allowNegativeStock),
              key: Key('$prefix-stock'),
              style: TextStyle(color: colors.error),
            ),
          if (needsAuthorization)
            Text(
              'Requiere autorización',
              key: Key('$prefix-authorization'),
              style: TextStyle(color: colors.error),
            ),
          if (error != null)
            Text(
              error,
              key: Key('$prefix-error'),
              style: TextStyle(color: colors.error),
            ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!fractional)
                IconButton(
                  key: Key('$prefix-minus'),
                  tooltip: 'Quitar uno',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: readOnly || line.quantity <= Decimal.one
                      ? null
                      : () => cart.setQuantity(
                          index,
                          line.quantity - Decimal.one,
                        ),
                ),
              TextButton(
                key: Key('$prefix-quantity'),
                onPressed: readOnly ? null : () => _editQuantity(context, ref),
                child: Text(_quantityText()),
              ),
              if (!fractional)
                IconButton(
                  key: Key('$prefix-plus'),
                  tooltip: 'Agregar uno',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: readOnly
                      ? null
                      : () => cart.setQuantity(
                          index,
                          line.quantity + Decimal.one,
                        ),
                ),
              IconButton(
                key: Key('$prefix-discount'),
                tooltip: 'Descuento',
                icon: const Icon(Icons.percent),
                onPressed: readOnly ? null : () => _discount(context, ref),
              ),
              IconButton(
                key: Key('$prefix-remove'),
                tooltip: 'Quitar',
                icon: const Icon(Icons.delete_outline),
                onPressed: readOnly ? null : () => cart.remove(index),
              ),
            ],
          ),
        ],
      ),
      trailing: calc == null
          ? null
          : Text(
              formatMxn(calc.total),
              key: Key('$prefix-total'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
    );
  }
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({required this.line});

  final CartLine line;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: quantityToInput(widget.line.quantity, widget.line.precision),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final quantity = parseQuantityInput(_controller.text, line.precision);
    return AlertDialog(
      title: Text(line.productName),
      content: QuantityField(
        key: const Key('cart-quantity-field'),
        controller: _controller,
        precision: line.precision,
        symbol: line.unitSymbol,
        autofocus: true,
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('cart-quantity-apply'),
          onPressed: quantity == null
              ? null
              : () => Navigator.of(context).pop(quantity),
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
