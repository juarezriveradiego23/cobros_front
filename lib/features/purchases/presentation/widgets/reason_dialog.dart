import 'package:material_ui/material_ui.dart';

/// Motivo de cerrar o cancelar una orden (1 a [reasonMax] caracteres).
/// Cierra con el motivo sin espacios a los lados o con `null` si se cancela.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({super.key, required this.title, this.message});

  static const int reasonMax = 200;

  final String title;
  final String? message;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    String? message,
  }) => showDialog<String>(
    context: context,
    builder: (_) => ReasonDialog(title: title, message: message),
  );

  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason.text.trim();
    final valid = reason.isNotEmpty && reason.length <= ReasonDialog.reasonMax;
    final message = widget.message;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[Text(message), const SizedBox(height: 8)],
            TextField(
              key: const Key('reason-input'),
              controller: _reason,
              autofocus: true,
              maxLength: ReasonDialog.reasonMax,
              decoration: const InputDecoration(labelText: 'Motivo'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
        FilledButton(
          key: const Key('reason-next'),
          onPressed: valid ? () => Navigator.of(context).pop(reason) : null,
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}
