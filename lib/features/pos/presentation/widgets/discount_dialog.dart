import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';

/// Descuento elegido; `discount` `null` lo quita.
typedef DiscountChoice = ({DiscountInput? discount});

final Decimal _hundred = Decimal.fromInt(100);

/// Valor válido para [type]: porcentaje de 0.01 a 100 o monto > 0, con a lo
/// sumo 2 decimales.
DiscountInput? parseDiscount(DiscountType type, String text) {
  final value = text.trim();
  if (!moneyPattern.hasMatch(value)) return null;
  final amount = Decimal.parse(value);
  if (amount <= Decimal.zero) return null;
  if (type == DiscountType.percent && amount > _hundred) return null;
  return DiscountInput(type, amount);
}

/// Descuento de una partida o de la venta: porcentaje o monto.
class DiscountDialog extends StatefulWidget {
  const DiscountDialog({super.key, required this.title, this.current});

  final String title;
  final DiscountInput? current;

  static Future<DiscountChoice?> show(
    BuildContext context, {
    required String title,
    DiscountInput? current,
  }) => showDialog<DiscountChoice>(
    context: context,
    builder: (_) => DiscountDialog(title: title, current: current),
  );

  @override
  State<DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<DiscountDialog> {
  late DiscountType _type;
  late final TextEditingController _value;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _type = current?.type ?? DiscountType.percent;
    _value = TextEditingController(
      text: current == null ? '' : current.value.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = parseDiscount(_type, _value.text);
    final percent = _type == DiscountType.percent;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<DiscountType>(
              segments: const [
                ButtonSegment(
                  value: DiscountType.percent,
                  label: Text('Porcentaje'),
                ),
                ButtonSegment(value: DiscountType.amount, label: Text('Monto')),
              ],
              selected: {_type},
              onSelectionChanged: (value) =>
                  setState(() => _type = value.single),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('discount-value'),
              controller: _value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: percent ? 'Porcentaje' : 'Monto',
                prefixText: percent ? null : r'$ ',
                suffixText: percent ? '%' : null,
                errorText: _value.text.isNotEmpty && parsed == null
                    ? (percent
                          ? 'Escribe de 0.01 a 100 con hasta 2 decimales'
                          : moneyInputHint)
                    : null,
                errorMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            key: const Key('discount-remove'),
            onPressed: () =>
                Navigator.of(context).pop<DiscountChoice>((discount: null)),
            child: const Text('Quitar descuento'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('discount-apply'),
          onPressed: parsed == null
              ? null
              : () =>
                    Navigator.of(context)
                        .pop<DiscountChoice>((discount: parsed)),
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
