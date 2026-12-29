import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/ticket_content.dart';

/// Vista previa de un documento de rollo (ticket o corte): los mismos
/// renglones que el PDF, en letra monoespaciada.
class TicketPreview extends StatelessWidget {
  const TicketPreview({super.key, required this.content});

  final TicketContent content;

  TextAlign _align(TicketAlign align) => switch (align) {
    TicketAlign.left => TextAlign.left,
    TicketAlign.center => TextAlign.center,
    TicketAlign.right => TextAlign.right,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in content.rows)
            Builder(
              builder: (context) {
                final style = TextStyle(
                  fontFamily: 'monospace',
                  fontSize: row.size + 4,
                  fontWeight: row.bold ? FontWeight.bold : FontWeight.normal,
                );
                final trailing = row.trailing;
                if (trailing == null) {
                  return Text(
                    row.text,
                    style: style,
                    textAlign: _align(row.align),
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(row.text, style: style)),
                    const SizedBox(width: 8),
                    Text(trailing, style: style),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
