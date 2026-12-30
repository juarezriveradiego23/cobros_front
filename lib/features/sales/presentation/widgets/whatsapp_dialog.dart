import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';

/// Número opcional para enviar el ticket por WhatsApp (no se guarda). Cierra
/// con el número normalizado (`phone` `null`: el usuario elige el contacto)
/// o con `null` si se cancela. Con [suggestions] muestra un `ChoiceChip` por
/// número (`Proveedor · 81 1234 5678`) que llena el campo; el número sigue
/// siendo editable.
class WhatsappDialog extends StatefulWidget {
  const WhatsappDialog({super.key, this.suggestions = const []});

  final List<({String label, String phone})> suggestions;

  static Future<({String? phone})?> show(
    BuildContext context, {
    List<({String label, String phone})> suggestions = const [],
  }) => showDialog<({String? phone})>(
    context: context,
    builder: (_) => WhatsappDialog(suggestions: suggestions),
  );

  @override
  State<WhatsappDialog> createState() => _WhatsappDialogState();
}

class _WhatsappDialogState extends State<WhatsappDialog> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final normalized = normalizePhone(_phone.text);
    final suggestions = widget.suggestions;
    return AlertDialog(
      title: const Text('Enviar por WhatsApp'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (suggestions.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, s) in suggestions.indexed)
                    ChoiceChip(
                      key: Key('whatsapp-suggestion-$i'),
                      label: Text('${s.label} · ${s.phone}'),
                      selected: _phone.text == s.phone,
                      onSelected: (_) => setState(() {
                        _phone.text = s.phone;
                        _phone.selection = TextSelection.collapsed(
                          offset: s.phone.length,
                        );
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('whatsapp-phone'),
              controller: _phone,
              autofocus: true,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Número (opcional)',
                helperText: 'Sin número, eliges el contacto en WhatsApp',
                errorText: normalized.error,
                errorMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            const Text(whatsappLinkNotice),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('whatsapp-send'),
          onPressed: normalized.error == null
              ? () => Navigator.of(context).pop((phone: normalized.phone))
              : null,
          child: const Text('Abrir WhatsApp'),
        ),
      ],
    );
  }
}
