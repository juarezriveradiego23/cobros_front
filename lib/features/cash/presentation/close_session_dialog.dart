import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_input.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Cerrar una sesión: efectivo contado (admite 0), esperado y diferencia
/// antes de confirmar, y nota opcional (vacía tras `trim` no se manda, R1).
/// Con [requireReason] (sesión de otro cajero) el motivo es obligatorio.
/// Cierra con [OperationSucceeded] y la sesión cerrada; si la sesión ya no
/// es la vigente, con [OperationFailed] tras avisar en un `SnackBar`.
class CloseSessionDialog extends ConsumerStatefulWidget {
  const CloseSessionDialog({
    super.key,
    required this.session,
    this.requireReason = false,
  });

  final CashSessionView session;
  final bool requireReason;

  static Future<OperationOutcome<CashSessionView>> show(
    BuildContext context, {
    required CashSessionView session,
    bool requireReason = false,
  }) async {
    final outcome = await showDialog<OperationOutcome<CashSessionView>>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          CloseSessionDialog(session: session, requireReason: requireReason),
    );
    return outcome ?? const OperationOutcome<CashSessionView>.cancelled();
  }

  @override
  ConsumerState<CloseSessionDialog> createState() => _CloseSessionDialogState();
}

class _CloseSessionDialogState extends ConsumerState<CloseSessionDialog> {
  static const int _notesMax = 500;
  static const int _reasonMax = 200;

  final _counted = TextEditingController();
  final _notes = TextEditingController();
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _counted.dispose();
    _notes.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit(Decimal counted) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notes = _notes.text;
    final reason = widget.requireReason ? _reason.text : null;
    final difference = counted - widget.session.expectedCash;
    setState(() => _error = null);
    final outcome = await ConfirmOperationDialog.show<CashSessionView>(
      context,
      title: 'Cerrar caja',
      summary: Text(
        '${widget.session.cashRegister.name}: contado ${formatMxn(counted)}, '
        'esperado ${formatMxn(widget.session.expectedCash)} '
        '(${differenceLabel(difference)})',
      ),
      confirmLabel: 'Cerrar caja',
      failureFrom: SalesFailure.from,
      run: (key) => ref
          .read(cashApiProvider)
          .close(
            widget.session.id,
            countedCash: counted,
            notes: notes,
            reason: reason,
            idempotencyKey: key,
          ),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded():
        navigator.pop(outcome);
      case OperationFailed(:final failure):
        if (cashSessionGoneCodes.contains(failure.code)) {
          ref.invalidate(currentCashSessionProvider);
          navigator.pop(outcome);
          messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        } else {
          setState(() => _error = failure.message);
        }
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final session = widget.session;
    final counted = parseCashAmount(_counted.text);
    final reason = _reason.text.trim();
    final error = _error;
    final canSubmit =
        counted != null &&
        _notes.text.trim().length <= _notesMax &&
        (!widget.requireReason ||
            (reason.isNotEmpty && reason.length <= _reasonMax));

    return AlertDialog(
      title: const Text('Cerrar caja'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${session.cashRegister.name} · ${session.cashier.displayName}',
              ),
              const SizedBox(height: 8),
              Text(
                'Efectivo esperado: ${formatMxn(session.expectedCash)}',
                key: const Key('close-expected'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('close-counted'),
                controller: _counted,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Efectivo contado',
                  prefixText: r'$ ',
                  errorText: _counted.text.isNotEmpty && counted == null
                      ? moneyInputHint
                      : null,
                  errorMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (counted != null) ...[
                const SizedBox(height: 8),
                Text(
                  differenceLabel(counted - session.expectedCash),
                  key: const Key('close-difference'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
              const SizedBox(height: 12),
              if (widget.requireReason)
                TextField(
                  key: const Key('close-reason'),
                  controller: _reason,
                  maxLength: _reasonMax,
                  decoration: const InputDecoration(
                    labelText: 'Motivo del cierre',
                    helperText: 'Obligatorio al cerrar la caja de otro cajero',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              TextField(
                key: const Key('close-notes'),
                controller: _notes,
                maxLength: _notesMax,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'Nota (opcional)'),
                onChanged: (_) => setState(() {}),
              ),
              if (error != null)
                Text(
                  error,
                  key: const Key('close-error'),
                  style: TextStyle(color: colors.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('close-cancel'),
          onPressed: () =>
              Navigator.of(context)
                  .pop(const OperationOutcome<CashSessionView>.cancelled()),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('close-submit'),
          onPressed: canSubmit ? () => _submit(counted) : null,
          child: const Text('Cerrar caja'),
        ),
      ],
    );
  }
}
