import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/widgets/cart_line_tile.dart';
import 'package:cobros_front/features/pos/presentation/widgets/discount_dialog.dart';
import 'package:cobros_front/features/pos/presentation/widgets/totals_view.dart';

/// Partidas, descuento general, "Vaciar" y totales en vivo. Con [readOnly]
/// (cobro pendiente o sin sesión) no se puede cambiar nada.
class CartView extends ConsumerWidget {
  const CartView({super.key, required this.settings, required this.readOnly});

  final PosSettings settings;
  final bool readOnly;

  Future<void> _globalDiscount(
    BuildContext context,
    WidgetRef ref,
    Cart cart,
  ) async {
    final choice = await DiscountDialog.show(
      context,
      title: 'Descuento general',
      current: cart.globalDiscount,
    );
    if (choice != null) {
      ref
          .read(cartControllerProvider.notifier)
          .setGlobalDiscount(choice.discount);
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vaciar carrito'),
        content: const Text('Se quitarán todas las partidas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('cart-clear-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) ref.read(cartControllerProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cartControllerProvider);
    final cart = state.cart;
    if (cart.isEmpty) {
      return const Center(child: Text('El carrito está vacío'));
    }
    final result = calculateCart(cart, settings.discountLimitPercent);
    final calcLines = result is CalcOk ? result.lines : const <CalcLine>[];
    final global = cart.globalDiscount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              for (final (i, line) in cart.lines.indexed)
                CartLineTile(
                  index: i,
                  line: line,
                  calc: i < calcLines.length ? calcLines[i] : null,
                  allowNegativeStock: settings.allowNegativeStock,
                  canAuthorizeDiscount: settings.canAuthorizeDiscount,
                  error: state.lineErrors[i + 1],
                  readOnly: readOnly,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                key: const Key('cart-global-discount'),
                onPressed: readOnly
                    ? null
                    : () => _globalDiscount(context, ref, cart),
                icon: const Icon(Icons.percent),
                label: Text(
                  global == null
                      ? 'Descuento general'
                      : 'Descuento general: '
                            '${global.type == DiscountType.percent ? '${global.value.toStringAsFixed(2)} %' : formatMxn(global.value)}',
                ),
              ),
              TextButton.icon(
                key: const Key('cart-clear'),
                onPressed: readOnly ? null : () => _clear(context, ref),
                icon: const Icon(Icons.remove_shopping_cart_outlined),
                label: const Text('Vaciar'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TotalsView(result: result),
        ),
      ],
    );
  }
}
