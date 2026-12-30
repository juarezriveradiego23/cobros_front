import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';

const String unitCostPositiveMessage = 'El costo debe ser mayor que 0';
const String discountFormatMessage =
    'Escribe el descuento con punto decimal y hasta 2 decimales';

/// Problema del costo sin IVA de una partida de compra (4 decimales, > 0).
String? unitCostProblem(String text) {
  final format = costProblem(text);
  if (format != null) return format;
  return Decimal.parse(text.trim()) > Decimal.zero
      ? null
      : unitCostPositiveMessage;
}

/// Partida de compra en captura (borrador y directa). Quien crea la lista la
/// libera con [dispose].
class PurchaseLineFields {
  PurchaseLineFields({
    required this.variantId,
    required this.title,
    required this.sku,
    required this.unit,
    required this.taxProfile,
    String quantity = '',
    String unitCost = '',
    DiscountInput? discount,
  }) : quantity = TextEditingController(text: quantity),
       unitCost = TextEditingController(text: unitCost),
       discountType = discount?.type,
       discountValue = TextEditingController(
         text: discount?.value.toStringAsFixed(2) ?? '',
       );

  final String variantId;

  /// Producto y variante, sin el nombre de la variante única.
  final String title;
  final String sku;
  final StockUnit unit;
  final TextEditingController quantity;
  final TextEditingController unitCost;
  TaxProfile taxProfile;
  DiscountType? discountType;
  final TextEditingController discountValue;

  /// Error de la API para esta partida.
  String? apiError;

  String? get quantityError => quantityProblem(quantity.text, unit.precision);

  String? get unitCostError => unitCostProblem(unitCost.text);

  String? get discountError {
    if (discountType == null) return null;
    return parseMoneyInput(discountValue.text) == null
        ? discountFormatMessage
        : null;
  }

  /// Sin problemas de captura (los rangos los revisa la calculadora).
  bool get isComplete =>
      quantityError == null && unitCostError == null && discountError == null;

  DiscountInput? get discount {
    final type = discountType;
    if (type == null) return null;
    return DiscountInput(type, parseMoneyInput(discountValue.text)!);
  }

  /// Entrada de la calculadora; solo si [isComplete].
  PurchaseLineInput input(int line) => PurchaseLineInput(
    line: line,
    quantity: parseQuantityInput(quantity.text, unit.precision)!,
    unitCost: parseCostInput(unitCost.text)!,
    taxProfile: taxProfile,
    discount: discount,
  );

  /// Partida para la API; solo si [isComplete].
  PurchaseLineDraft toDraft() => PurchaseLineDraft(
    variantId: variantId,
    quantity: parseQuantityInput(quantity.text, unit.precision)!,
    precision: unit.precision,
    unitCost: parseCostInput(unitCost.text)!,
    taxProfile: taxProfile,
    discount: discount,
  );

  void dispose() {
    quantity.dispose();
    unitCost.dispose();
    discountValue.dispose();
  }
}

/// Editor de una partida: cantidad con la precisión de la unidad, costo sin
/// IVA, tasa, descuento (ninguno, % o monto), su importe en vivo ([calc]) y
/// el [error] de la calculadora o de la API. Claves
/// `purchase-line-<index>-…`.
class PurchaseLineEditor extends StatelessWidget {
  const PurchaseLineEditor({
    super.key,
    required this.index,
    required this.fields,
    required this.onChanged,
    required this.onRemove,
    this.calc,
    this.error,
    this.enabled = true,
  });

  final int index;
  final PurchaseLineFields fields;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  final PurchaseLineCalc? calc;
  final String? error;
  final bool enabled;

  void _changed() {
    fields.apiError = null;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final f = fields;
    final calc = this.calc;
    final error = this.error;
    return Card(
      shape: error == null
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.error),
              borderRadius: BorderRadius.circular(12),
            ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('${index + 1}. ${f.title} (${f.sku})')),
                IconButton(
                  key: Key('purchase-line-$index-remove'),
                  tooltip: 'Quitar partida',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: enabled ? onRemove : null,
                ),
              ],
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 160,
                  child: QuantityField(
                    key: Key('purchase-line-$index-quantity'),
                    controller: f.quantity,
                    precision: f.unit.precision,
                    symbol: f.unit.symbol,
                    enabled: enabled,
                    onChanged: (_) => _changed(),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextFormField(
                    key: Key('purchase-line-$index-cost'),
                    controller: f.unitCost,
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autovalidateMode: AutovalidateMode.always,
                    decoration: const InputDecoration(
                      labelText: 'Costo sin IVA',
                      prefixText: r'$',
                      errorMaxLines: 3,
                    ),
                    validator: (v) => unitCostProblem(v ?? ''),
                    onChanged: (_) => _changed(),
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<TaxProfile>(
                    key: Key('purchase-line-$index-tax'),
                    initialValue: f.taxProfile,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tasa'),
                    items: [
                      for (final p in TaxProfile.values)
                        DropdownMenuItem(value: p, child: Text(p.label)),
                    ],
                    onChanged: enabled
                        ? (p) {
                            if (p == null) return;
                            f.taxProfile = p;
                            _changed();
                          }
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<DiscountType?>(
                  key: Key('purchase-line-$index-discount-type'),
                  segments: const [
                    ButtonSegment(value: null, label: Text('Sin descuento')),
                    ButtonSegment(
                      value: DiscountType.percent,
                      label: Text('%'),
                    ),
                    ButtonSegment(
                      value: DiscountType.amount,
                      label: Text('Monto'),
                    ),
                  ],
                  selected: {f.discountType},
                  onSelectionChanged: enabled
                      ? (selection) {
                          f.discountType = selection.first;
                          _changed();
                        }
                      : null,
                ),
                if (f.discountType != null)
                  SizedBox(
                    width: 160,
                    child: TextFormField(
                      key: Key('purchase-line-$index-discount'),
                      controller: f.discountValue,
                      enabled: enabled,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      autovalidateMode: AutovalidateMode.always,
                      decoration: InputDecoration(
                        labelText: 'Descuento',
                        prefixText: f.discountType == DiscountType.amount
                            ? r'$'
                            : null,
                        suffixText: f.discountType == DiscountType.percent
                            ? '%'
                            : null,
                        errorMaxLines: 3,
                      ),
                      validator: (_) => f.discountError,
                      onChanged: (_) => _changed(),
                    ),
                  ),
              ],
            ),
            if (calc != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Importe ${formatMxn(calc.netAmount)} + IVA '
                  '${formatMxn(calc.taxAmount)} = '
                  '${formatMxn(calc.totalAmount)}',
                  key: Key('purchase-line-$index-amount'),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  key: Key('purchase-line-$index-error'),
                  style: TextStyle(color: colors.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
