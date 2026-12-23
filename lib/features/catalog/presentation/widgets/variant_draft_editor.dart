import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/barcode_input.dart';
import 'package:cobros_front/features/catalog/presentation/widgets/price_breakdown_view.dart';

/// Texto bajo el precio cuando el usuario no tiene `prices.update`.
const String noPricePermissionMessage =
    'Sin permiso para fijar precios: la variante quedará sin precio';

/// Error bajo los campos de las variantes cuando un alta con varias variantes
/// choca con un SKU o código existente (la API no dice cuál).
const String maybeTakenMessage = 'Revisa este valor: puede estar en uso';

/// Un atributo en edición (nombre y valor).
class AttributeRow {
  AttributeRow({String name = '', String value = ''})
    : name = TextEditingController(text: name),
      value = TextEditingController(text: value);

  final TextEditingController name;
  final TextEditingController value;

  VariantAttribute toAttribute() =>
      VariantAttribute(name: name.text.trim(), value: value.text.trim());

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

/// Variante que se captura en el alta (o en "Agregar variante"). Guarda los
/// controladores y los errores que vienen de la API.
class VariantDraft {
  VariantDraft();

  final name = TextEditingController();
  final sku = TextEditingController();
  final price = TextEditingController();
  final List<AttributeRow> attributes = [];
  final List<String> barcodes = [];
  bool generateBarcode = false;

  /// Errores de la API bajo el SKU y bajo el campo de código.
  String? skuError;
  String? barcodeError;

  bool get hasSku => sku.text.trim().isNotEmpty;

  NewVariant toNewVariant({required bool includePrice}) {
    final name = this.name.text.trim();
    final sku = this.sku.text.trim();
    return NewVariant(
      name: name.isEmpty ? null : name,
      sku: sku.isEmpty ? null : sku,
      attributes: [for (final a in attributes) a.toAttribute()],
      price: includePrice ? parseMoneyInput(price.text) : null,
      barcodes: List.of(barcodes),
      generateBarcode: generateBarcode && barcodes.length < maxBarcodes,
    );
  }

  void dispose() {
    name.dispose();
    sku.dispose();
    price.dispose();
    for (final a in attributes) {
      a.dispose();
    }
  }
}

/// Lista de atributos clave/valor (hasta 5, nombres sin repetir).
class AttributesEditor extends StatefulWidget {
  const AttributesEditor({
    super.key,
    required this.rows,
    required this.keyPrefix,
  });

  final List<AttributeRow> rows;
  final String keyPrefix;

  @override
  State<AttributesEditor> createState() => _AttributesEditorState();
}

class _AttributesEditorState extends State<AttributesEditor> {
  String? _validateName(AttributeRow row, String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Escribe el atributo';
    if (text.length > attributeMax) return 'Máximo $attributeMax caracteres';
    final repeated = widget.rows.where(
      (r) => r.name.text.trim().toLowerCase() == text.toLowerCase(),
    );
    return repeated.length > 1 ? 'Atributo repetido' : null;
  }

  static String? _validateValue(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Escribe el valor';
    return text.length > attributeMax
        ? 'Máximo $attributeMax caracteres'
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: Key('${widget.keyPrefix}-attr-$i-name'),
                    controller: rows[i].name,
                    decoration: const InputDecoration(
                      labelText: 'Atributo',
                      hintText: 'Color',
                    ),
                    validator: (v) => _validateName(rows[i], v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: Key('${widget.keyPrefix}-attr-$i-value'),
                    controller: rows[i].value,
                    decoration: const InputDecoration(
                      labelText: 'Valor',
                      hintText: 'Rojo',
                    ),
                    validator: _validateValue,
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar atributo',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() => rows.removeAt(i).dispose()),
                ),
              ],
            ),
          ),
        TextButton.icon(
          key: Key('${widget.keyPrefix}-add-attribute'),
          onPressed: rows.length >= maxAttributes
              ? null
              : () => setState(() => rows.add(AttributeRow())),
          icon: const Icon(Icons.add),
          label: const Text('Agregar atributo'),
        ),
      ],
    );
  }
}

/// Variante del formulario de alta: nombre, atributos, SKU opcional, precio
/// con desglose en vivo (oculto sin `prices.update`), códigos y "Generar
/// código interno". Las claves de sus campos empiezan con [keyPrefix].
class VariantDraftEditor extends StatefulWidget {
  const VariantDraftEditor({
    super.key,
    required this.draft,
    required this.keyPrefix,
    required this.profile,
    required this.canSetPrice,
    this.title,
    this.onRemove,
  });

  final VariantDraft draft;
  final String keyPrefix;
  final TaxProfile profile;
  final bool canSetPrice;
  final String? title;
  final VoidCallback? onRemove;

  @override
  State<VariantDraftEditor> createState() => _VariantDraftEditorState();
}

class _VariantDraftEditorState extends State<VariantDraftEditor> {
  VariantDraft get _draft => widget.draft;

  String? _addBarcode(String code) {
    if (_draft.barcodes.contains(code)) return 'Ese código ya está en la lista';
    final generated = _draft.generateBarcode ? 1 : 0;
    if (_draft.barcodes.length + generated >= maxBarcodes) {
      return 'Una variante admite hasta $maxBarcodes códigos de barras';
    }
    setState(() {
      _draft.barcodes.add(code);
      _draft.barcodeError = null;
    });
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final prefix = widget.keyPrefix;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.title != null || widget.onRemove != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title ?? '',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (widget.onRemove != null)
                IconButton(
                  tooltip: 'Quitar variante',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.onRemove,
                ),
            ],
          ),
        TextFormField(
          key: Key('$prefix-name'),
          controller: _draft.name,
          decoration: const InputDecoration(
            labelText: 'Nombre de la variante',
            helperText: 'Opcional; si lo dejas vacío se arma con los atributos',
          ),
          validator: (v) => (v?.trim().length ?? 0) > variantNameMax
              ? 'Máximo $variantNameMax caracteres'
              : null,
        ),
        const SizedBox(height: 8),
        AttributesEditor(rows: _draft.attributes, keyPrefix: prefix),
        TextFormField(
          key: Key('$prefix-sku'),
          controller: _draft.sku,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'SKU',
            helperText: 'Si lo dejas vacío se genera',
            errorText: _draft.skuError,
          ),
          onChanged: (_) {
            if (_draft.skuError != null) {
              setState(() => _draft.skuError = null);
            }
          },
          validator: (v) {
            final text = v?.trim() ?? '';
            return text.isEmpty || skuPattern.hasMatch(text)
                ? null
                : skuRuleMessage;
          },
        ),
        const SizedBox(height: 8),
        if (widget.canSetPrice) ...[
          TextFormField(
            key: Key('$prefix-price'),
            controller: _draft.price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Precio (IVA incluido)',
              helperText: moneyInputHint,
              prefixText: r'$ ',
            ),
            onChanged: (_) => setState(() {}),
            validator: (v) {
              final text = v?.trim() ?? '';
              return text.isEmpty || parseMoneyInput(text) != null
                  ? null
                  : moneyInputHint;
            },
          ),
          if (_draft.price.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: PriceBreakdownView(
                price: _draft.price.text,
                profile: widget.profile,
              ),
            ),
        ] else
          Text(
            noPricePermissionMessage,
            key: Key('$prefix-no-price'),
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        if (_draft.barcodes.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (i, code) in _draft.barcodes.indexed)
                InputChip(
                  avatar: i == 0 ? const Icon(Icons.star, size: 16) : null,
                  label: Text(code),
                  onDeleted: () => setState(() => _draft.barcodes.remove(code)),
                ),
            ],
          ),
        BarcodeInput(
          fieldKey: Key('$prefix-barcode'),
          errorText: _draft.barcodeError,
          enabled: _draft.barcodes.length < maxBarcodes,
          onSubmitted: _addBarcode,
        ),
        CheckboxListTile(
          key: Key('$prefix-generate'),
          contentPadding: EdgeInsets.zero,
          value: _draft.generateBarcode,
          title: const Text('Generar código interno'),
          subtitle: const Text('EAN-13 de la organización'),
          onChanged: _draft.barcodes.length >= maxBarcodes
              ? null
              : (v) => setState(() => _draft.generateBarcode = v ?? false),
        ),
      ],
    );
  }
}
