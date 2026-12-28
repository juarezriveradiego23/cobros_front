import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/product_images_section.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/variant_card.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/variant_draft_editor.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/product_stock_section.dart';

/// Detalle de un producto (`/products/:id`) con las acciones que permite la
/// sesión. Sin `products.update` es solo lectura.
class ProductDetailPage extends ConsumerStatefulWidget {
  const ProductDetailPage({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends ConsumerState<ProductDetailPage> {
  bool _busy = false;

  /// Recarga el producto y, si se dibujan, sus existencias.
  void _refresh() {
    ref.invalidate(productDetailProvider(widget.productId));
    ref.invalidate(productStockProvider(widget.productId));
  }

  Future<void> _edit() async {
    final saved = await context.push<bool>(
      '/products/${widget.productId}/edit',
    );
    if (saved == true && mounted) _refresh();
  }

  Future<void> _toggleActive(ProductDetail product) async {
    final deactivate = product.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(deactivate ? 'Desactivar producto' : 'Reactivar producto'),
        content: Text(
          deactivate
              ? '${product.name} dejará de aparecer en la lista de activos y '
                    'en la búsqueda por código.'
              : '${product.name} volverá a estar disponible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(deactivate ? 'Desactivar' : 'Reactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final api = ref.read(catalogApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await (deactivate
          ? api.deactivate(product.id)
          : api.reactivate(product.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            deactivate ? 'Producto desactivado' : 'Producto reactivado',
          ),
        ),
      );
      _refresh();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addVariant(ProductDetail product, bool canSetPrice) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AddVariantDialog(
        productId: product.id,
        profile: product.taxProfile,
        canSetPrice: canSetPrice,
      ),
    );
    if (saved == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final detail = ref.watch(productDetailProvider(widget.productId));
    final canUpdate = me?.can('products.update') ?? false;
    final canDeactivate = me?.can('products.deactivate') ?? false;
    final canChangePrice = me?.can('prices.update') ?? false;
    final canReadStock = me?.can('inventory.read') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del producto')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AuthFailure.from(e).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _refresh,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (product) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              product.name,
              key: const Key('product-detail-name'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ProductStatusChip(isActive: product.isActive),
            ),
            if (product.description != null)
              _Field('Descripción', product.description!),
            _Field('Perfil de IVA', product.taxProfile.label),
            _Field('Unidad', '${product.unit.name} (${product.unit.symbol})'),
            _Field('Categoría', product.category?.path ?? 'Sin categoría'),
            _Field('Marca', product.brand?.name ?? 'Sin marca'),
            _Field('Clave SAT de producto', product.satProductKey ?? '—'),
            _Field('Clave SAT de unidad', product.satUnitKey ?? '—'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (canUpdate)
                  FilledButton.icon(
                    key: const Key('product-edit'),
                    onPressed: _busy ? null : _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
                if (canDeactivate)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _toggleActive(product),
                    icon: Icon(
                      product.isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    label: Text(product.isActive ? 'Desactivar' : 'Reactivar'),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            ProductImagesSection(
              product: product,
              canEdit: canUpdate,
              onChanged: _refresh,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Variantes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (canUpdate)
                  TextButton.icon(
                    key: const Key('product-add-variant'),
                    onPressed: _busy || product.variants.length >= maxVariants
                        ? null
                        : () => _addVariant(product, canChangePrice),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar variante'),
                  ),
              ],
            ),
            for (final variant in product.variants)
              VariantCard(
                key: ValueKey(variant.id),
                variant: variant,
                taxProfile: product.taxProfile,
                canUpdate: canUpdate,
                canChangePrice: canChangePrice,
                canDeactivate: canDeactivate,
                onChanged: _refresh,
              ),
            if (canReadStock) ...[
              const SizedBox(height: 24),
              ProductStockSection(productId: product.id),
            ],
          ],
        ),
      ),
    );
  }
}

/// Chip Activo/Inactivo.
class ProductStatusChip extends StatelessWidget {
  const ProductStatusChip({super.key, required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isActive ? colors.primary : colors.outline;
    return Chip(
      label: Text(isActive ? 'Activo' : 'Inactivo'),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color),
    );
  }
}

/// "Agregar variante" del detalle: reutiliza [VariantDraftEditor]. Sin
/// `prices.update` no hay campo de precio y la petición no lleva `price`.
/// `sku_taken` y `barcode_taken` van bajo su campo.
class AddVariantDialog extends ConsumerStatefulWidget {
  const AddVariantDialog({
    super.key,
    required this.productId,
    required this.profile,
    required this.canSetPrice,
  });

  final String productId;
  final TaxProfile profile;
  final bool canSetPrice;

  @override
  ConsumerState<AddVariantDialog> createState() => _AddVariantDialogState();
}

class _AddVariantDialogState extends ConsumerState<AddVariantDialog> {
  final _formKey = GlobalKey<FormState>();
  final _draft = VariantDraft();
  bool _saving = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _draft.skuError = null;
      _draft.barcodeError = null;
    });
    try {
      await ref
          .read(catalogApiProvider)
          .addVariant(
            widget.productId,
            _draft.toNewVariant(includePrice: widget.canSetPrice),
          );
      messenger.showSnackBar(
        const SnackBar(content: Text('Variante agregada')),
      );
      navigator.pop(true);
    } catch (e) {
      final failure = AuthFailure.from(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (failure.code == 'sku_taken') _draft.skuError = failure.message;
        if (failure.code == 'barcode_taken') {
          _draft.barcodeError = failure.message;
        }
      });
      if (failure.code != 'sku_taken' && failure.code != 'barcode_taken') {
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar variante'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: VariantDraftEditor(
              draft: _draft,
              keyPrefix: 'variant-new',
              profile: widget.profile,
              canSetPrice: widget.canSetPrice,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('variant-new-save'),
          onPressed: _saving ? null : _save,
          child: const Text('Agregar'),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label),
      subtitle: Text(value),
    );
  }
}
