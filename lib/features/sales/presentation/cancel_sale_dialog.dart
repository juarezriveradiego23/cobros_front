import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/presentation/widgets/supervisor_fields.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

/// Cancelar una venta (design §16.6): motivo y, sin `sales.cancel`, usuario
/// y PIN del supervisor. La clave se toma al abrir y se repite en cada envío
/// mientras siga abierto: un PIN incorrecto deja el diálogo abierto (PIN
/// vacío, motivo y usuario intactos) y un error reintentable cambia el botón
/// a "Reintentar". Al reintentar con la misma clave el motivo y el supervisor
/// quedan bloqueados, como en `ConfirmOperationDialog`: para cambiarlos hay
/// que cerrar y volver a empezar (clave nueva). Solo un PIN incorrecto en el
/// reintento vuelve a habilitar al supervisor, que no entra al hash de la
/// clave. Si la API responde `idempotency_key_reused`, se consulta la venta:
/// si ya está cancelada, cierra con ella como si fuera un 200. Cualquier otro
/// error cierra, avisa y refresca el detalle. Con 200 cierra con la venta
/// cancelada.
class CancelSaleDialog extends ConsumerStatefulWidget {
  const CancelSaleDialog({super.key, required this.sale});

  final SaleDetail sale;

  static Future<SaleDetail?> show(
    BuildContext context, {
    required SaleDetail sale,
  }) => showDialog<SaleDetail>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CancelSaleDialog(sale: sale),
  );

  @override
  ConsumerState<CancelSaleDialog> createState() => _CancelSaleDialogState();
}

class _CancelSaleDialogState extends ConsumerState<CancelSaleDialog> {
  static const int _reasonMax = 200;

  /// Una clave por apertura del diálogo.
  late final String _key;
  final _reason = TextEditingController();
  final _username = TextEditingController();
  final _pin = TextEditingController();
  bool _sending = false;
  String? _pinError;
  String? _error;
  bool _retry = false;

  @override
  void initState() {
    super.initState();
    _key = ref.read(operationKeyGeneratorProvider)();
  }

  @override
  void dispose() {
    _reason.dispose();
    _username.dispose();
    _pin.dispose();
    super.dispose();
  }

  bool get _needsSupervisor =>
      !(ref.read(currentUserProvider)?.can('sales.cancel') ?? false);

  Future<void> _submit() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final supervisor = _needsSupervisor
        ? supervisorFrom(_username.text, _pin.text)
        : null;
    setState(() {
      _sending = true;
      _pinError = null;
      _error = null;
    });
    try {
      final cancelled = await ref
          .read(salesApiProvider)
          .cancel(
            widget.sale.id,
            reason: _reason.text,
            idempotencyKey: _key,
            supervisor: supervisor,
          );
      navigator.pop(cancelled);
    } catch (e) {
      final failure = SalesFailure.from(e);
      if (!mounted) return;
      if (failure.code == 'idempotency_key_reused') {
        final current = await _currentSale();
        if (!mounted) return;
        if (current?.status == SaleStatus.cancelled) {
          navigator.pop(current);
          return;
        }
      }
      if (failure.code == 'invalid_supervisor_credentials') {
        _pin.clear();
        setState(() {
          _sending = false;
          _pinError = failure.message;
        });
      } else if (failure.retryable) {
        setState(() {
          _sending = false;
          _retry = true;
          _error = failure.message;
        });
      } else {
        ref.invalidate(saleDetailProvider(widget.sale.id));
        navigator.pop();
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  /// La venta como está en el servidor, o `null` si no se pudo consultar.
  Future<SaleDetail?> _currentSale() async {
    try {
      return await ref.read(salesApiProvider).get(widget.sale.id);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final needsSupervisor = _needsSupervisor;
    final reason = _reason.text.trim();
    final hasCard = widget.sale.payments.any(
      (p) => p.method == PaymentMethod.card,
    );
    final ready =
        !_sending &&
        reason.isNotEmpty &&
        reason.length <= _reasonMax &&
        (!needsSupervisor || supervisorFrom(_username.text, _pin.text) != null);
    final error = _error;

    return AlertDialog(
      title: Text('Cancelar la venta ${widget.sale.folio}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasCard)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Anula el cargo en la terminal',
                    key: const Key('cancel-card-notice'),
                    style: TextStyle(color: colors.error),
                  ),
                ),
              TextField(
                key: const Key('cancel-reason'),
                controller: _reason,
                enabled: !_sending && !_retry,
                maxLength: _reasonMax,
                decoration: const InputDecoration(labelText: 'Motivo'),
                onChanged: (_) => setState(() {}),
              ),
              if (_retry)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Para cambiar el motivo, cierra y vuelve a empezar',
                    key: const Key('cancel-retry-locked'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (needsSupervisor)
                SupervisorFields(
                  username: _username,
                  pin: _pin,
                  pinError: _pinError,
                  enabled: !_sending && (!_retry || _pinError != null),
                  keyPrefix: 'cancel-supervisor',
                  title: 'Autoriza un supervisor con permiso para cancelar',
                  onChanged: () => setState(() {}),
                ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  key: const Key('cancel-error'),
                  style: TextStyle(color: colors.error),
                ),
              ],
              if (_sending) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('cancel-close'),
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
        FilledButton(
          key: const Key('cancel-confirm'),
          onPressed: ready ? _submit : null,
          child: Text(_retry ? 'Reintentar' : 'Cancelar venta'),
        ),
      ],
    );
  }
}
