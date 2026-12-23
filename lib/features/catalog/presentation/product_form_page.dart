import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/variant_draft_editor.dart';

/// Alta (`/products/new`) o, con [productId], edición de los datos generales
/// (`/products/:id/edit`). El alta cierra con el id del producto nuevo; la
/// edición con `true` si guardó y `false` si no había cambios.
class ProductFormPage extends ConsumerWidget {
  const ProductFormPage({super.key, this.productId});

  /// `null` en el alta.
  final String? productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = productId;
    if (id == null) return const _ProductForm(product: null);
    return ref
        .watch(productDetailProvider(id))
        .when(
          data: (product) => _ProductForm(product: product),
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('Editar producto')),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            appBar: AppBar(title: const Text('Editar producto')),
            body: Center(child: Text(AuthFailure.from(e).message)),
          ),
        );
  }
}

class _ProductForm extends ConsumerStatefulWidget {
  const _ProductForm({required this.product});

  final ProductDetail? product;

  @override
  ConsumerState<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<_ProductForm> {
  final _formKey = GlobalKey<FormState>();
  late final ProductDetail? _before = widget.product;
  late final _name = TextEditingController(text: _before?.name);
  late final _description = TextEditingController(text: _before?.description);
  late final _satProductKey = TextEditingController(
    text: _before?.satProductKey,
  );
  late final _satUnitKey = TextEditingController(text: _before?.satUnitKey);
  late String? _unitId = _before?.unit.id;
  late String? _categoryId = _before?.category?.id;
  late String? _brandId = _before?.brand?.id;
  late TaxProfile _taxProfile = _before?.taxProfile ?? TaxProfile.iva16;
  final List<VariantDraft> _drafts = [VariantDraft()];
  bool _saving = false;

  bool get _isEdit => _before != null;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _satProductKey.dispose();
    _satUnitKey.dispose();
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  String? _optional(String text) {
    final value = text.trim();
    return value.isEmpty ? null : value;
  }

  void _clearApiErrors() {
    for (final d in _drafts) {
      d.skuError = null;
      d.barcodeError = null;
    }
  }

  Future<void> _save(bool canChangePrices) async {
    setState(_clearApiErrors);
    if (!_formKey.currentState!.validate()) return;
    if (_isEdit) {
      await _saveChanges(canChangePrices);
    } else {
      await _create(canChangePrices);
    }
  }

  Future<void> _create(bool canChangePrices) async {
    final api = ref.read(catalogApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final router = GoRouter.maybeOf(context);
    setState(() => _saving = true);
    try {
      final created = await api.create(
        NewProduct(
          name: _name.text.trim(),
          description: _optional(_description.text),
          unitId: _unitId!,
          categoryId: _categoryId,
          brandId: _brandId,
          taxProfile: canChangePrices ? _taxProfile : null,
          satProductKey: _optional(_satProductKey.text),
          satUnitKey: _optional(_satUnitKey.text)?.toUpperCase(),
          variants: [
            for (final d in _drafts)
              d.toNewVariant(includePrice: canChangePrices),
          ],
        ),
      );
      messenger.showSnackBar(const SnackBar(content: Text('Producto creado')));
      // Solo `pop` completa el `push` de la lista (replace no lo hace).
      if (navigator.canPop()) {
        navigator.pop(created.id);
      } else {
        router?.go('/products/${created.id}');
      }
    } catch (e) {
      if (!mounted) return;
      final failure = AuthFailure.from(e);
      final attributed = _attribute(failure);
      setState(() => _saving = false);
      if (!attributed) {
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  /// `sku_taken`/`barcode_taken` (design §12.4). Con una variante el mensaje
  /// va bajo su campo; con varias, SnackBar (lo pone quien llama) y aviso en
  /// las variantes que tienen ese valor capturado. Devuelve `true` si ya no
  /// hace falta el SnackBar.
  bool _attribute(AuthFailure failure) {
    final code = failure.code;
    if (code != 'sku_taken' && code != 'barcode_taken') return false;
    final single = _drafts.length == 1;
    for (final d in _drafts) {
      final text = single ? failure.message : maybeTakenMessage;
      if (code == 'sku_taken' && d.hasSku) d.skuError = text;
      if (code == 'barcode_taken' && d.barcodes.isNotEmpty) {
        d.barcodeError = text;
      }
    }
    if (single) {
      final d = _drafts.single;
      return code == 'sku_taken' ? d.hasSku : d.barcodes.isNotEmpty;
    }
    return false;
  }

  Future<void> _saveChanges(bool canChangePrices) async {
    final before = _before!;
    final changes = ProductChanges.diff(
      before,
      ProductFormValues(
        name: _name.text,
        description: _description.text,
        unitId: _unitId!,
        categoryId: _categoryId,
        brandId: _brandId,
        taxProfile: _taxProfile,
        satProductKey: _satProductKey.text,
        satUnitKey: _satUnitKey.text,
      ),
      canChangePrices: canChangePrices,
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (changes.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Sin cambios')));
      navigator.pop(false);
      return;
    }
    final priced = before.pricedActiveVariants;
    if (changes.taxProfile != null && priced > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cambiar perfil de IVA'),
          content: Text(
            'Se recalculará el desglose de $priced '
            '${priced == 1 ? 'precio' : 'precios'}; el precio final no cambia.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cambiar perfil'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(catalogApiProvider).update(before.id, changes);
      messenger.showSnackBar(
        const SnackBar(content: Text('Producto actualizado')),
      );
      navigator.pop(true);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canChangePrices = user?.can('prices.update') ?? false;
    final units = ref.watch(activeUnitsProvider);
    final categories = ref.watch(activeCategoriesProvider);
    final brands = ref.watch(activeBrandsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Editar producto' : 'Nuevo producto'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('product-name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: (v) {
                final text = v?.trim() ?? '';
                if (text.isEmpty) return 'Escribe el nombre';
                return text.length > productNameMax
                    ? 'Máximo $productNameMax caracteres'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('product-description'),
              controller: _description,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Descripción (opcional)',
              ),
              validator: (v) => (v?.trim().length ?? 0) > descriptionMax
                  ? 'Máximo $descriptionMax caracteres'
                  : null,
            ),
            const SizedBox(height: 12),
            units.when(
              data: _unitField,
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(AuthFailure.from(e).message),
            ),
            const SizedBox(height: 12),
            categories.when(
              data: _categoryField,
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(AuthFailure.from(e).message),
            ),
            const SizedBox(height: 12),
            brands.when(
              data: _brandField,
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(AuthFailure.from(e).message),
            ),
            const SizedBox(height: 12),
            DropdownMenu<TaxProfile>(
              key: const Key('product-tax-profile'),
              enabled: canChangePrices,
              expandedInsets: EdgeInsets.zero,
              initialSelection: _taxProfile,
              label: const Text('Perfil de IVA'),
              helperText: canChangePrices
                  ? null
                  : 'Sin permiso para cambiar precios ni el perfil de IVA',
              dropdownMenuEntries: [
                for (final p in TaxProfile.values)
                  DropdownMenuEntry(value: p, label: p.label),
              ],
              onSelected: (p) {
                if (p != null) setState(() => _taxProfile = p);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('product-sat-product-key'),
              controller: _satProductKey,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Clave SAT de producto (opcional)',
                helperText: satProductKeyRuleMessage,
              ),
              validator: (v) {
                final text = v?.trim() ?? '';
                return text.isEmpty || satProductKeyPattern.hasMatch(text)
                    ? null
                    : satProductKeyRuleMessage;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('product-sat-unit-key'),
              controller: _satUnitKey,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Clave SAT de unidad (opcional)',
                helperText: satUnitKeyRuleMessage,
              ),
              validator: (v) {
                final text = v?.trim().toUpperCase() ?? '';
                return text.isEmpty || satUnitKeyPattern.hasMatch(text)
                    ? null
                    : satUnitKeyRuleMessage;
              },
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 24),
              Text('Variantes', style: Theme.of(context).textTheme.titleMedium),
              for (final (i, draft) in _drafts.indexed)
                Card(
                  key: ObjectKey(draft),
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: VariantDraftEditor(
                      draft: draft,
                      keyPrefix: 'variant-$i',
                      profile: _taxProfile,
                      canSetPrice: canChangePrices,
                      title: 'Variante ${i + 1}',
                      onRemove: _drafts.length == 1
                          ? null
                          : () => setState(() => _drafts.removeAt(i).dispose()),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('product-add-variant-draft'),
                  onPressed: _drafts.length >= maxVariants
                      ? null
                      : () => setState(() => _drafts.add(VariantDraft())),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar otra variante'),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Podrás agregar imágenes después de guardar'),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('product-save'),
              onPressed: _saving ? null : () => _save(canChangePrices),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Guardar cambios' : 'Crear producto'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unitField(List<UnitInfo> active) {
    // En la edición se conserva la unidad actual aunque esté inactiva.
    final current = _before?.unit;
    final options = <UnitRef>[
      ...active,
      if (current != null && !active.any((u) => u.id == current.id)) current,
    ];
    final selected = options.where((u) => u.id == _unitId).firstOrNull;
    return DropdownButtonFormField<String>(
      key: const Key('product-unit'),
      initialValue: selected?.id,
      decoration: InputDecoration(
        labelText: 'Unidad',
        helperText: selected != null && selected.allowsFraction
            ? 'Admite fracciones (${selected.precision} decimales)'
            : null,
      ),
      items: [
        for (final u in options)
          DropdownMenuItem(value: u.id, child: Text('${u.name} (${u.symbol})')),
      ],
      onChanged: (value) => setState(() => _unitId = value),
      validator: (value) => value == null ? 'Elige una unidad' : null,
    );
  }

  Widget _categoryField(List<CategoryInfo> active) {
    final current = _before?.category;
    final options = <(String, String)>[
      for (final c in active) (c.id, c.path),
      if (current != null && !active.any((c) => c.id == current.id))
        (current.id, current.path),
    ];
    return DropdownButtonFormField<String?>(
      key: const Key('product-category'),
      initialValue: _categoryId,
      decoration: const InputDecoration(labelText: 'Categoría'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Sin categoría')),
        for (final (id, path) in options)
          DropdownMenuItem(value: id, child: Text(path)),
      ],
      onChanged: (value) => setState(() => _categoryId = value),
    );
  }

  Widget _brandField(List<BrandInfo> active) {
    final current = _before?.brand;
    final options = <(String, String)>[
      for (final b in active) (b.id, b.name),
      if (current != null && !active.any((b) => b.id == current.id))
        (current.id, current.name),
    ];
    return DropdownButtonFormField<String?>(
      key: const Key('product-brand'),
      initialValue: _brandId,
      decoration: const InputDecoration(labelText: 'Marca'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Sin marca')),
        for (final (id, name) in options)
          DropdownMenuItem(value: id, child: Text(name)),
      ],
      onChanged: (value) => setState(() => _brandId = value),
    );
  }
}
