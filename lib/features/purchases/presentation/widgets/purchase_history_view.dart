import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/purchases/domain/purchase_models.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Texto de un cambio de estado: `Borrador → Autorizada` o `Creada:
/// Borrador`.
String purchaseHistoryTitle(PurchaseHistoryEntry entry) {
  final from = entry.fromStatus;
  return from == null
      ? 'Creada: ${entry.status.label}'
      : '${from.label} → ${entry.status.label}';
}

/// Historial de estados de la orden: estado, usuario, fecha, motivo y
/// recepción. Claves `purchase-history-<i>`.
class PurchaseHistoryView extends StatelessWidget {
  const PurchaseHistoryView({super.key, required this.history});

  final List<PurchaseHistoryEntry> history;

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const Text('Sin cambios de estado');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, h) in history.indexed)
          ListTile(
            key: Key('purchase-history-$i'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.history),
            title: Text(purchaseHistoryTitle(h)),
            subtitle: Text(
              [
                '${_dateFormat.format(h.at.toLocal())} · ${h.actor.username}',
                if (h.reason case final reason?) 'Motivo: $reason',
                if (h.receipt case final receipt?) 'Recepción ${receipt.folio}',
              ].join('\n'),
            ),
          ),
      ],
    );
  }
}
