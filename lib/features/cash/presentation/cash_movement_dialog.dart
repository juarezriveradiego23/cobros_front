import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Entrada o retiro de efectivo: importe (> 0) y motivo. Confirma con
/// [ConfirmOperationDialog]; un error de negocio deja el formulario abierto
/// con el mensaje (junto al importe para `insufficient_cash`). Si la sesión
/// ya no es la vigente, cierra, avisa y refresca la sesión. Cierra con el
/// movimiento registrado.
class CashMovementDialog extends ConsumerStatefulWidget {
  const CashMovementDialog({
    super.key,
    required this.session,
    required this.type,
  });

  final CashSessionView session;
  final CashMovementType type;

  static Future<CashMovementView?> show(
    BuildContext context, {
    required CashSessionView session,
    required CashMovementType type,
  }) => showDialog<CashMovementView>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CashMovementDialog(session: session, type: type),
  );

  @override
  ConsumerState<CashMovementDialog> createState() => _CashMovementDialogState();
}

class _CashMovementDialogState extends ConsumerState<CashMovementDialog> {
  static const int _reasonMax = 200;

  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String? _amountError;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit(Decimal amount, String reason) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _amountError = null;
      _error = null;
    });
    final outcome = await ConfirmOperationDialog.show<CashMovementView>(
      context,
      title: 'Registrar ${widget.type.label.toLowerCase()}',
      summary: Text('${widget.type.label} de ${formatMxn(amount)}: $reason'),
      confirmLabel: 'Registrar',
      failureFrom: SalesFailure.from,
      run: (key) => ref
          .read(cashApiProvider)
          .movement(
            widget.session.id,
            type: widget.type,
            amount: amount,
            reason: reason,
            idempotencyKey: key,
          ),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded(:final result):
        navigator.pop(result);
      case OperationFailed(:final failure):
        if (cashSessionGoneCodes.contains(failure.code)) {
          ref.invalidate(currentCashSessionProvider);
          navigator.pop();
          messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        } else if (failure.code == 'insufficient_cash' ||
            failure.code == 'validation_failed') {
          setState(() => _amountError = failure.message);
        } else {
          setState(() => _error = failure.message);
        }
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = parseMoneyInput(_amount.text);
    final reason = _reason.text.trim();
    final error = _error;
    final canSubmit =
        amount != null && reason.isNotEmpty && reason.length <= _reasonMax;

    return AlertDialog(
      title: Text(widget.type.label),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Efectivo esperado: ${formatMxn(widget.session.expectedCash)}',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('movement-amount'),
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Importe',
                prefixText: r'$ ',
                errorText:
                    _amountError ??
                    (_amount.text.isNotEmpty && amount == null
                        ? moneyInputHint
                        : null),
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() => _amountError = null),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('movement-reason'),
              controller: _reason,
              maxLength: _reasonMax,
              decoration: const InputDecoration(labelText: 'Motivo'),
              onChanged: (_) => setState(() {}),
            ),
            if (error != null)
              Text(
                error,
                key: const Key('movement-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('movement-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('movement-submit'),
          onPressed: canSubmit ? () => _submit(amount, reason) : null,
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}
