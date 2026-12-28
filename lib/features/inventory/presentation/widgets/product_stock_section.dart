import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

/// Existencias de un producto en el detalle (con `inventory.read`): por
/// variante, una fila por almacén activo con existencia, disponible, mínimo
/// y el acceso al kardex. Una sola petición ([productStockProvider]).
class ProductStockSection extends ConsumerWidget {
  const ProductStockSection({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stock = ref.watch(productStockProvider(productId));
    final theme = Theme.of(context);
    return Column(
      key: const Key('product-stock'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Existencias', style: theme.textTheme.titleMedium),
        stock.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: LinearProgressIndicator(),
          ),
          error: (e, _) => Row(
            children: [
              Expanded(child: Text(InventoryFailure.from(e).message)),
              TextButton(
                onPressed: () =>
                    ref.invalidate(productStockProvider(productId)),
                child: const Text('Reintentar'),
              ),
            ],
          ),
          data: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final v in data.variants) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${v.variant.name} (${v.variant.sku})',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (v.warehouses.isEmpty) const Text('Sin almacenes activos'),
                for (final entry in v.warehouses)
                  _StockEntryTile(
                    key: Key(
                      'product-stock-${v.variant.id}-${entry.warehouse.id}',
                    ),
                    variantId: v.variant.id,
                    entry: entry,
                    unit: data.unit,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StockEntryTile extends StatelessWidget {
  const _StockEntryTile({
    super.key,
    required this.variantId,
    required this.entry,
    required this.unit,
  });

  final String variantId;
  final StockEntry entry;
  final StockUnit unit;

  @override
  Widget build(BuildContext context) {
    final minimum = entry.minimum;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(entry.warehouse.label),
      subtitle: Text(
        'Existencia ${unit.format(entry.onHand)} · '
        'Disponible ${unit.format(entry.available)} · '
        '${minimum == null ? 'Sin mínimo' : 'Mínimo ${unit.format(minimum)}'}',
        style: entry.belowMinimum
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
      trailing: TextButton(
        key: Key('product-stock-kardex-$variantId-${entry.warehouse.id}'),
        onPressed: () => context.push<Object?>(
          '/inventory/kardex/$variantId/${entry.warehouse.id}',
        ),
        child: const Text('Kardex'),
      ),
    );
  }
}
