import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/domain/purchase_whatsapp.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/widgets/whatsapp_dialog.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';
import 'package:cobros_front/shared/widgets/pdf_actions_bar.dart';

/// Compartir, Descargar PDF, Imprimir (si hay impresora) y Enviar por
/// WhatsApp de la orden de compra (design de compras §15.5). El PDF en carta
/// sale de `purchaseOrderPdfBuilderProvider` y se vuelve a generar solo si
/// cambia el contenido; el texto y los teléfonos sugeridos salen del
/// [detail] que la API devolvió (AC-014).
class PurchaseOrderActionsBar extends ConsumerWidget {
  const PurchaseOrderActionsBar({super.key, required this.detail});

  final PurchaseOrderDetail detail;

  Future<void> _whatsapp(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final exporter = ref.read(documentExporterProvider);
    final text = whatsappPurchaseOrderText(detail);
    final choice = await WhatsappDialog.show(
      context,
      suggestions: purchaseOrderPhones(detail),
    );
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
  Widget build(BuildContext context, WidgetRef ref) {
    final content = buildPurchaseOrderContent(detail);
    return PdfActionsBar.document(
      document: content,
      filename: content.filename,
      build: ({required compress}) => ref.read(purchaseOrderPdfBuilderProvider)(
        content,
        compress: compress,
      ),
      keyPrefix: 'purchase-pdf',
      extraActions: [
        OutlinedButton.icon(
          key: const Key('purchase-whatsapp'),
          onPressed: () => _whatsapp(context, ref),
          icon: const Icon(Icons.chat_outlined),
          label: const Text('Enviar por WhatsApp'),
        ),
      ],
    );
  }
}
