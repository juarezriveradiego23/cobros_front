import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_input.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/pos/presentation/pos_page.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Errores que se muestran junto al selector de caja.
const Set<String> _registerErrorCodes = {
  'invalid_cash_register',
  'cash_register_busy',
  'cash_register_inactive',
  'cash_register_not_found',
};

/// Aviso al abrir la caja: flotante y por encima de la barra de acciones del
/// POS, para que "Cobrar (F9)" siga visible y se pueda tocar mientras dura.
SnackBar cashOpenedSnackBar() => const SnackBar(
  content: Text('Caja abierta'),
  behavior: SnackBarBehavior.floating,
  margin: EdgeInsets.fromLTRB(16, 0, 16, posActionBarClearance),
);

/// Abrir caja: cajas activas libres y fondo inicial (admite 0). Al abrir, o
/// si la API dice que ya hay una sesión (R4), refresca
/// [currentCashSessionProvider] y la página muestra la sesión.
class OpenSessionForm extends ConsumerStatefulWidget {
  const OpenSessionForm({super.key});

  @override
  ConsumerState<OpenSessionForm> createState() => _OpenSessionFormState();
}

class _OpenSessionFormState extends ConsumerState<OpenSessionForm> {
  final _float = TextEditingController();
  String? _registerId;
  String? _registerError;
  String? _error;

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  Future<void> _open(CashRegisterView register, Decimal amount) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _registerError = null;
    });
    final outcome = await ConfirmOperationDialog.show<CashSessionView>(
      context,
      title: 'Abrir caja',
      summary: Text(
        '${register.name} con fondo inicial de ${formatMxn(amount)}',
      ),
      confirmLabel: 'Abrir caja',
      failureFrom: SalesFailure.from,
      run: (key) => ref
          .read(cashApiProvider)
          .open(register.id, amount, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded():
        messenger.showSnackBar(cashOpenedSnackBar());
        ref.invalidate(currentCashSessionProvider);
      case OperationFailed(:final failure):
        if (cashSessionGoneCodes.contains(failure.code)) {
          messenger.showSnackBar(SnackBar(content: Text(failure.message)));
          ref.invalidate(currentCashSessionProvider);
        } else if (_registerErrorCodes.contains(failure.code)) {
          setState(() => _registerError = failure.message);
          ref.invalidate(activeCashRegistersProvider);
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
    final registers = ref.watch(activeCashRegistersProvider);
    final free = [
      for (final r in registers.value ?? const <CashRegisterView>[])
        if (r.isFree) r,
    ];
    // Con una sola caja libre se elige sola.
    final registerId = _registerId ?? (free.length == 1 ? free.first.id : null);
    final selected = free.where((r) => r.id == registerId).firstOrNull;
    final amount = parseCashAmount(_float.text);
    final error = _error;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Abrir caja', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            if (registers.isLoading && !registers.hasValue)
              const LinearProgressIndicator()
            else if (registers.hasError && !registers.hasValue)
              Text(
                SalesFailure.from(registers.error!).message,
                style: TextStyle(color: colors.error),
              )
            else if (free.isEmpty)
              const Text('No hay cajas libres', key: Key('open-no-registers'))
            else
              DropdownButtonFormField<String>(
                key: const Key('open-register'),
                initialValue: selected?.id,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Caja',
                  errorText: _registerError,
                  errorMaxLines: 3,
                ),
                items: [
                  for (final r in free)
                    DropdownMenuItem(
                      key: Key('open-register-${r.code}'),
                      value: r.id,
                      child: Text('${r.name} · ${r.branch.name}'),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _registerId = value;
                  _registerError = null;
                }),
              ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('open-float'),
              controller: _float,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Fondo inicial',
                prefixText: r'$ ',
                errorText: _float.text.isNotEmpty && amount == null
                    ? moneyInputHint
                    : null,
                errorMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                key: const Key('open-error'),
                style: TextStyle(color: colors.error),
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('open-session'),
                onPressed: selected == null || amount == null
                    ? null
                    : () => _open(selected, amount),
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('Abrir caja'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
