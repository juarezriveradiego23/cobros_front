import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/purchases/domain/due_date.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';

/// Largo máximo del folio de la factura (como la API).
const int invoiceFolioMax = 40;

/// Folio y fecha (≤ hoy) de la factura del proveedor, ambos opcionales.
/// [date] es `YYYY-MM-DD`.
class InvoiceFields extends StatelessWidget {
  const InvoiceFields({
    super.key,
    required this.folio,
    required this.date,
    required this.onDateChanged,
    this.onChanged,
    this.enabled = true,
  });

  final TextEditingController folio;
  final String? date;
  final ValueChanged<String?> onDateChanged;
  final VoidCallback? onChanged;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = date;
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: today,
      initialDate: current == null ? today : DateTime.parse(current),
    );
    if (picked != null) onDateChanged(localDate(picked));
  }

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 220,
          child: TextFormField(
            key: const Key('invoice-folio'),
            controller: folio,
            enabled: enabled,
            maxLength: invoiceFolioMax,
            decoration: const InputDecoration(
              labelText: 'Folio de la factura (opcional)',
            ),
            onChanged: (_) => onChanged?.call(),
          ),
        ),
        OutlinedButton.icon(
          key: const Key('invoice-date'),
          onPressed: enabled ? () => _pick(context) : null,
          icon: const Icon(Icons.event_outlined),
          label: Text(
            date == null
                ? 'Fecha de la factura'
                : 'Factura del ${formatDayText(date)}',
          ),
        ),
        if (date != null)
          IconButton(
            key: const Key('invoice-date-clear'),
            tooltip: 'Quitar fecha',
            icon: const Icon(Icons.clear),
            onPressed: enabled ? () => onDateChanged(null) : null,
          ),
      ],
    );
  }
}
