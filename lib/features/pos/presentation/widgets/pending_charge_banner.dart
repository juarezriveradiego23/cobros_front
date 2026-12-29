import 'package:material_ui/material_ui.dart';

/// Aviso de un cobro enviado sin respuesta definitiva, con "Reintentar" y
/// "Descartar" (que pide confirmación).
class PendingChargeBanner extends StatelessWidget {
  const PendingChargeBanner({
    super.key,
    required this.onRetry,
    required this.onDiscard,
    this.busy = false,
  });

  final VoidCallback onRetry;
  final VoidCallback onDiscard;
  final bool busy;

  Future<void> _confirmDiscard(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descartar el cobro'),
        content: const Text(
          'Si el cobro sí se registró, búscalo en Ventas antes de cobrar otra '
          'vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('pending-discard-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) onDiscard();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      key: const Key('pending-banner'),
      leading: const Icon(Icons.sync_problem_outlined),
      content: const Text('Hay un cobro sin confirmar'),
      actions: [
        TextButton(
          key: const Key('pending-discard'),
          onPressed: busy ? null : () => _confirmDiscard(context),
          child: const Text('Descartar'),
        ),
        FilledButton(
          key: const Key('pending-retry'),
          onPressed: busy ? null : onRetry,
          child: const Text('Reintentar'),
        ),
      ],
    );
  }
}
