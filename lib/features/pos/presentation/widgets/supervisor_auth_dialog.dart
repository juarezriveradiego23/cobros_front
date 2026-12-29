import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/pos/presentation/checkout_controller.dart';
import 'package:cobros_front/features/pos/presentation/widgets/supervisor_fields.dart';

/// Usuario y PIN del supervisor para reintentar el cobro pendiente desde el
/// banner (design §16.6, §16.7 paso 8). Con otro 403 de supervisor sigue
/// abierto con el mensaje nuevo y el PIN vacío; con cualquier otro resultado
/// cierra con él. "Cancelar" cierra con `null` y deja el pendiente igual.
class SupervisorAuthDialog extends ConsumerStatefulWidget {
  const SupervisorAuthDialog({super.key, required this.message});

  /// Mensaje del error que pidió la autorización.
  final String message;

  static Future<ConfirmResult?> show(
    BuildContext context, {
    required String message,
  }) => showDialog<ConfirmResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SupervisorAuthDialog(message: message),
  );

  @override
  ConsumerState<SupervisorAuthDialog> createState() =>
      _SupervisorAuthDialogState();
}

class _SupervisorAuthDialogState extends ConsumerState<SupervisorAuthDialog> {
  final _username = TextEditingController();
  final _pin = TextEditingController();
  late String _message = widget.message;
  bool _sending = false;

  @override
  void dispose() {
    _username.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _authorize() async {
    final supervisor = supervisorFrom(_username.text, _pin.text);
    if (supervisor == null) return;
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    final result = await ref
        .read(checkoutControllerProvider.notifier)
        .retryPending(supervisor);
    if (!mounted) return;
    if (result case ConfirmNeedsSupervisor(:final failure)) {
      _pin.clear();
      setState(() {
        _sending = false;
        _message = failure.message;
      });
      return;
    }
    navigator.pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final ready = supervisorFrom(_username.text, _pin.text) != null;
    return AlertDialog(
      title: const Text('Autorizar el cobro'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _message,
              key: const Key('supervisor-auth-message'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            SupervisorFields(
              username: _username,
              pin: _pin,
              enabled: !_sending,
              keyPrefix: 'supervisor-auth',
              onChanged: () => setState(() {}),
            ),
            if (_sending) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('supervisor-auth-cancel'),
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('supervisor-auth-confirm'),
          onPressed: ready && !_sending ? _authorize : null,
          child: const Text('Autorizar'),
        ),
      ],
    );
  }
}
