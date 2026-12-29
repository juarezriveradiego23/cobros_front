import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

/// Cómo terminó un [ConfirmOperationDialog].
sealed class OperationOutcome<T> {
  const OperationOutcome();

  const factory OperationOutcome.success(T result) = OperationSucceeded<T>;
  const factory OperationOutcome.failed(InventoryFailure failure) =
      OperationFailed<T>;
  const factory OperationOutcome.cancelled() = OperationCancelled<T>;
}

class OperationSucceeded<T> extends OperationOutcome<T> {
  const OperationSucceeded(this.result);

  final T result;
}

class OperationFailed<T> extends OperationOutcome<T> {
  const OperationFailed(this.failure);

  final InventoryFailure failure;
}

class OperationCancelled<T> extends OperationOutcome<T> {
  const OperationCancelled();
}

/// Confirma un comando que mueve existencias (aplicar, enviar, recibir) con
/// una clave de idempotencia tomada al abrir el diálogo. "Reintentar" (tras un
/// error de red, del servidor o `concurrent_update`) repite con la misma
/// clave; abrirlo otra vez genera otra. Un error de negocio cierra con
/// [OperationFailed]. [failureFrom] convierte el error (por defecto
/// [InventoryFailure.from]; la caja pasa `SalesFailure.from`).
class ConfirmOperationDialog<T> extends ConsumerStatefulWidget {
  const ConfirmOperationDialog({
    super.key,
    required this.title,
    required this.summary,
    required this.confirmLabel,
    required this.run,
    this.failureFrom = InventoryFailure.from,
  });

  final String title;
  final Widget summary;
  final String confirmLabel;
  final Future<T> Function(String idempotencyKey) run;
  final InventoryFailure Function(Object error) failureFrom;

  /// Abre el diálogo; cerrar sin elegir cuenta como cancelado.
  static Future<OperationOutcome<T>> show<T>(
    BuildContext context, {
    required String title,
    required Widget summary,
    required String confirmLabel,
    required Future<T> Function(String idempotencyKey) run,
    InventoryFailure Function(Object error) failureFrom = InventoryFailure.from,
  }) async {
    final outcome = await showDialog<OperationOutcome<T>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ConfirmOperationDialog<T>(
        title: title,
        summary: summary,
        confirmLabel: confirmLabel,
        run: run,
        failureFrom: failureFrom,
      ),
    );
    return outcome ?? OperationOutcome<T>.cancelled();
  }

  @override
  ConsumerState<ConfirmOperationDialog<T>> createState() =>
      _ConfirmOperationDialogState<T>();
}

class _ConfirmOperationDialogState<T>
    extends ConsumerState<ConfirmOperationDialog<T>> {
  /// Una clave por apertura del diálogo.
  late final String _key;
  bool _running = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _key = ref.read(operationKeyGeneratorProvider)();
  }

  Future<void> _confirm() async {
    final navigator = Navigator.of(context);
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await widget.run(_key);
      navigator.pop(OperationOutcome<T>.success(result));
    } catch (e) {
      final failure = widget.failureFrom(e);
      if (!mounted) return;
      if (failure.retryable) {
        setState(() {
          _running = false;
          _error = failure.message;
        });
      } else {
        navigator.pop(OperationOutcome<T>.failed(failure));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            widget.summary,
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error,
                key: const Key('operation-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_running) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('operation-cancel'),
          onPressed: _running
              ? null
              : () =>
                    Navigator.of(context).pop(OperationOutcome<T>.cancelled()),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('operation-confirm'),
          onPressed: _running ? null : _confirm,
          child: Text(error == null ? widget.confirmLabel : 'Reintentar'),
        ),
      ],
    );
  }
}
