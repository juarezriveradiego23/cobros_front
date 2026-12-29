import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/widgets/whatsapp_dialog.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';
import 'package:cobros_front/shared/widgets/pdf_actions_bar.dart';

/// Compartir, Descargar PDF, Enviar por WhatsApp e Imprimir (si hay
/// impresora) del ticket (design §16.9). Las páginas pasan
/// `buildTicketContent(sale)` y `whatsappTicketText(sale)`; el PDF se vuelve
/// a generar si cambia [content] y WhatsApp usa siempre el [whatsappText]
/// vigente.
class TicketActionsBar extends ConsumerWidget {
  const TicketActionsBar({
    super.key,
    required this.content,
    required this.whatsappText,
  });

  final TicketContent content;
  final String whatsappText;

  Future<void> _whatsapp(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final exporter = ref.read(documentExporterProvider);
    final text = whatsappText;
    final choice = await WhatsappDialog.show(context);
    if (choice == null) return;
    final outcome = await exporter.openUrl(whatsappUri(choice.phone, text));
    if (outcome is! ActionFailed) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text(ExportMessages.whatsappFailed),
        action: SnackBarAction(
          label: 'Copiar',
          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PdfActionsBar(
    content: content,
    keyPrefix: 'ticket',
    extraActions: [
      OutlinedButton.icon(
        key: const Key('ticket-whatsapp'),
        onPressed: () => _whatsapp(context, ref),
        icon: const Icon(Icons.chat_outlined),
        label: const Text('Enviar por WhatsApp'),
      ),
    ],
  );
}
