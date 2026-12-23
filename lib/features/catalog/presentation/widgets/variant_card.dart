import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/barcode_input.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/price_breakdown_view.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/price_history_sheet.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/variant_draft_editor.dart';

/// Variante en el detalle del producto con sus acciones según permisos.
/// Llama a [onChanged] después de cada cambio para recargar el detalle.
class VariantCard extends ConsumerStatefulWidget {
  const VariantCard({
    super.key,
    required this.variant,
    required this.taxProfile,
    required this.canUpdate,
    required this.canChangePrice,
    required this.canDeactivate,
    required this.onChanged,
  });

  final Variant variant;
  final TaxProfile taxProfile;
  final bool canUpdate;
  final bool canChangePrice;
  final bool canDeactivate;
  final VoidCallback onChanged;

  @override
  ConsumerState<VariantCard> createState() => _VariantCardState();
}

class _VariantCardState extends ConsumerState<VariantCard> {
  bool _busy = false;

  Variant get _variant => widget.variant;

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      widget.onChanged();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// `barcode_taken` va bajo el campo; otros errores en SnackBar.
  Future<String?> _addBarcode(String code) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(catalogApiProvider).addBarcode(_variant.id, code);
      messenger.showSnackBar(const SnackBar(content: Text('Código agregado')));
      widget.onChanged();
      return null;
    } catch (e) {
      final failure = AuthFailure.from(e);
      if (failure.code == 'barcode_taken') return failure.message;
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      return null;
    }
  }

  Future<void> _edit() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditVariantDialog(variant: _variant),
    );
    if (saved == true && mounted) widget.onChanged();
  }

  Future<void> _changePrice() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _ChangePriceDialog(variant: _variant, profile: widget.taxProfile),
    );
    if (saved == true && mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final variant = _variant;
    final api = ref.read(catalogApiProvider);
    final muted = !variant.isActive;
    final price = variant.price;

    return Card(
      key: Key('variant-card-${variant.id}'),
      color: muted ? theme.colorScheme.surfaceContainerHighest : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    variant.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: muted ? theme.colorScheme.outline : null,
                    ),
                  ),
                ),
                if (muted) const Chip(label: Text('Inactiva')),
              ],
            ),
            Text('SKU ${variant.sku}'),
            if (variant.attributes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final a in variant.attributes)
                    Chip(
                      label: Text('${a.name}: ${a.value}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (price == null)
              const Text('Sin precio')
            else
              PriceBreakdownView.server(price),
            const SizedBox(height: 8),
            Text('Códigos de barras', style: theme.textTheme.titleSmall),
            if (variant.barcodes.isEmpty) const Text('Sin códigos'),
            for (final barcode in variant.barcodes)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  barcode.isPrimary ? Icons.star : Icons.qr_code_2,
                  semanticLabel: barcode.isPrimary ? 'Principal' : null,
                ),
                title: Text(barcode.code),
                subtitle: barcode.isGenerated
                    ? const Text('Código interno')
                    : null,
                trailing: widget.canUpdate
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!barcode.isPrimary)
                            IconButton(
                              tooltip: 'Marcar como principal',
                              icon: const Icon(Icons.star_border),
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => api.setPrimaryBarcode(
                                        variant.id,
                                        barcode.id,
                                      ),
                                      'Código principal actualizado',
                                    ),
                            ),
                          IconButton(
                            tooltip: 'Quitar código',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    () => api.removeBarcode(
                                      variant.id,
                                      barcode.id,
                                    ),
                                    'Código quitado',
                                  ),
                          ),
                        ],
                      )
                    : null,
              ),
            if (widget.canUpdate) ...[
              const SizedBox(height: 8),
              BarcodeInput(
                fieldKey: Key('variant-${variant.id}-barcode'),
                enabled: !_busy && variant.barcodes.length < maxBarcodes,
                onSubmitted: _addBarcode,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.canUpdate) ...[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar variante'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || variant.barcodes.length >= maxBarcodes
                        ? null
                        : () => _run(
                            () => api.generateBarcode(variant.id),
                            'Código interno generado',
                          ),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Generar código interno'),
                  ),
                ],
                if (widget.canChangePrice)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _changePrice,
                    icon: const Icon(Icons.price_change_outlined),
                    label: const Text('Cambiar precio'),
                  ),
                TextButton.icon(
                  onPressed: () => PriceHistorySheet.show(
                    context,
                    variantId: variant.id,
                    title: variant.name,
                  ),
                  icon: const Icon(Icons.history),
                  label: const Text('Historial de precios'),
                ),
                if (widget.canDeactivate)
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => variant.isActive
                                ? api.deactivateVariant(variant.id)
                                : api.reactivateVariant(variant.id),
                            variant.isActive
                                ? 'Variante desactivada'
                                : 'Variante reactivada',
                          ),
                    icon: Icon(
                      variant.isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    label: Text(
                      variant.isActive
                          ? 'Desactivar variante'
                          : 'Reactivar variante',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Nombre, SKU y atributos de una variante; `sku_taken` va bajo el SKU.
class _EditVariantDialog extends ConsumerStatefulWidget {
  const _EditVariantDialog({required this.variant});

  final Variant variant;

  @override
  ConsumerState<_EditVariantDialog> createState() => _EditVariantDialogState();
}

class _EditVariantDialogState extends ConsumerState<_EditVariantDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.variant.name);
  late final _sku = TextEditingController(text: widget.variant.sku);
  late final List<AttributeRow> _attributes = [
    for (final a in widget.variant.attributes)
      AttributeRow(name: a.name, value: a.value),
  ];
  String? _skuError;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    for (final a in _attributes) {
      a.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final changes = VariantChanges.diff(
      widget.variant,
      name: _name.text,
      sku: _sku.text,
      attributes: [for (final a in _attributes) a.toAttribute()],
    );
    final navigator = Navigator.of(context);
    if (changes.isEmpty) {
      navigator.pop(false);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(catalogApiProvider)
          .updateVariant(widget.variant.id, changes);
      messenger.showSnackBar(
        const SnackBar(content: Text('Variante actualizada')),
      );
      navigator.pop(true);
    } catch (e) {
      final failure = AuthFailure.from(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (failure.code == 'sku_taken') _skuError = failure.message;
      });
      if (failure.code != 'sku_taken') {
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar variante'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('edit-variant-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) {
                    final text = v?.trim() ?? '';
                    if (text.isEmpty) return 'Escribe el nombre';
                    return text.length > variantNameMax
                        ? 'Máximo $variantNameMax caracteres'
                        : null;
                  },
                ),
                TextFormField(
                  key: const Key('edit-variant-sku'),
                  controller: _sku,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'SKU',
                    errorText: _skuError,
                  ),
                  onChanged: (_) {
                    if (_skuError != null) setState(() => _skuError = null);
                  },
                  validator: (v) => skuPattern.hasMatch(v?.trim() ?? '')
                      ? null
                      : skuRuleMessage,
                ),
                const SizedBox(height: 8),
                AttributesEditor(rows: _attributes, keyPrefix: 'edit-variant'),
              ],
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
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

/// Precio nuevo con el desglose en vivo según el perfil del producto.
class _ChangePriceDialog extends ConsumerStatefulWidget {
  const _ChangePriceDialog({required this.variant, required this.profile});

  final Variant variant;
  final TaxProfile profile;

  @override
  ConsumerState<_ChangePriceDialog> createState() => _ChangePriceDialogState();
}

class _ChangePriceDialogState extends ConsumerState<_ChangePriceDialog> {
  late final _price = TextEditingController(
    text: widget.variant.price == null
        ? ''
        : moneyToJson(widget.variant.price!.price),
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseMoneyInput(_price.text);
    if (amount == null) {
      setState(() => _error = moneyInputHint);
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(catalogApiProvider).setPrice(widget.variant.id, amount);
      messenger.showSnackBar(
        const SnackBar(content: Text('Precio actualizado')),
      );
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cambiar precio · ${widget.variant.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('change-price-field'),
            controller: _price,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Precio (IVA incluido)',
              helperText: moneyInputHint,
              prefixText: r'$ ',
              errorText: _error,
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 8),
          PriceBreakdownView(price: _price.text, profile: widget.profile),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Guardar precio'),
        ),
      ],
    );
  }
}
