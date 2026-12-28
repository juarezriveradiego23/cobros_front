import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/domain/quantity.dart';

/// Campo de cantidad con la validación de [quantityProblem] para la unidad
/// ([precision] decimales, [symbol] como sufijo). Con [allowEmpty], vacío es
/// válido (p. ej. quitar el mínimo). [errorText] muestra un error de la API.
class QuantityField extends StatelessWidget {
  const QuantityField({
    super.key,
    required this.controller,
    required this.precision,
    this.symbol,
    this.label = 'Cantidad',
    this.helperText,
    this.allowZero = false,
    this.allowEmpty = false,
    this.errorText,
    this.onChanged,
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final int precision;
  final String? symbol;
  final String label;
  final String? helperText;
  final bool allowZero;
  final bool allowEmpty;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      keyboardType: TextInputType.numberWithOptions(decimal: precision > 0),
      autovalidateMode: AutovalidateMode.always,
      decoration: InputDecoration(
        labelText: label,
        suffixText: symbol,
        helperText: helperText,
        errorText: errorText,
        errorMaxLines: 3,
      ),
      validator: (value) {
        final text = value ?? '';
        if (allowEmpty && text.trim().isEmpty) return null;
        return quantityProblem(text, precision, allowZero: allowZero);
      },
      onChanged: onChanged,
    );
  }
}
