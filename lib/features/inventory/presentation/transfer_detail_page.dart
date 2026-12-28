import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

String _when(DateTime at, ActorRef? by) =>
    '${_dateFormat.format(at.toLocal())} · ${by?.username ?? 'Sistema'}';

/// Detalle de una transferencia (`/inventory/transfers/:id`): enviadas,
/// recibidas y faltantes, y las acciones según el estado (con
/// `inventory.transfer`).
class TransferDetailPage extends ConsumerStatefulWidget {
  const TransferDetailPage({super.key, required this.transferId});

  final String transferId;

  @override
  ConsumerState<TransferDetailPage> createState() => _TransferDetailPageState();
}

class _TransferDetailPageState extends ConsumerState<TransferDetailPage> {
  bool _busy = false;
  InventoryFailure? _failure;

  void _refresh() => ref.invalidate(transferDetailProvider(widget.transferId));

  Future<void> _edit() async {
    final saved = await context.push<bool>(
      '/inventory/transfers/${widget.transferId}/edit',
    );
    if (saved == true && mounted) {
      setState(() => _failure = null);
      _refresh();
    }
  }

  Future<void> _receive() async {
    final received = await context.push<bool>(
      '/inventory/transfers/${widget.transferId}/receive',
    );
    if (received == true && mounted) _refresh();
  }

  Future<void> _cancel(TransferDetail t) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar transferencia'),
        content: Text(
          'La transferencia ${t.folio} quedará cancelada y no moverá '
          'existencias.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            key: const Key('transfer-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancelar transferencia'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(transfersApiProvider).cancel(t.id);
      messenger.showSnackBar(
        const SnackBar(content: Text('Transferencia cancelada')),
      );
      _refresh();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(TransferDetail t) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(transfersApiProvider);
    final outcome = await ConfirmOperationDialog.show(
      context,
      title: 'Enviar ${t.folio}',
      summary: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${t.source.label} → ${t.destination.label}'),
          Text(
            '${t.items.length} '
            '${t.items.length == 1 ? 'partida' : 'partidas'}; las existencias '
            'salen del origen al confirmar.',
            key: const Key('send-summary'),
          ),
        ],
      ),
      confirmLabel: 'Enviar',
      run: (key) => api.send(t.id, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded():
        setState(() => _failure = null);
        messenger.showSnackBar(
          SnackBar(content: Text('Transferencia ${t.folio} enviada')),
        );
        _refresh();
      case OperationFailed(:final failure):
        setState(() => _failure = failure);
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        if (failure.code == 'invalid_document_state') _refresh();
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final canTransfer = me?.can('inventory.transfer') ?? false;
    final showCosts = me?.can('inventory.read_costs') ?? false;
    final detail = ref.watch(transferDetailProvider(widget.transferId));
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de la transferencia')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AuthFailure.from(e).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _refresh,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (t) {
          final failure = _failure;
          final total = t.shortageValueTotal;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t.folio,
                key: const Key('transfer-folio'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: DocumentStatusChip(
                  label: t.status.label,
                  highlight:
                      t.status == TransferStatus.draft ||
                      t.status == TransferStatus.sent,
                ),
              ),
              _Field('Origen', t.source.label),
              _Field('Destino', t.destination.label),
              if (t.notes != null) _Field('Notas', t.notes!),
              _Field('Creada', _when(t.createdAt, t.createdBy)),
              if (t.sentAt != null)
                _Field('Enviada', _when(t.sentAt!, t.sentBy)),
              if (t.receivedAt != null)
                _Field('Recibida', _when(t.receivedAt!, t.receivedBy)),
              if (t.cancelledAt != null)
                _Field('Cancelada', _when(t.cancelledAt!, t.cancelledBy)),
              if (showCosts && total != null)
                _Field('Valor de los faltantes', formatMxn(total)),
              if (canTransfer) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (t.status == TransferStatus.draft) ...[
                      FilledButton.icon(
                        key: const Key('transfer-send'),
                        onPressed: _busy ? null : () => _send(t),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Enviar'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('transfer-edit'),
                        onPressed: _busy ? null : _edit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar'),
                      ),
                      TextButton.icon(
                        key: const Key('transfer-cancel'),
                        onPressed: _busy ? null : () => _cancel(t),
                        icon: const Icon(Icons.close),
                        label: const Text('Cancelar'),
                      ),
                    ],
                    if (t.status == TransferStatus.sent)
                      FilledButton.icon(
                        key: const Key('transfer-receive'),
                        onPressed: _busy ? null : _receive,
                        icon: const Icon(Icons.move_to_inbox_outlined),
                        label: const Text('Recibir'),
                      ),
                  ],
                ),
              ],
              if (failure != null && failure.line == null) ...[
                const SizedBox(height: 8),
                Text(failure.message, style: TextStyle(color: colors.error)),
              ],
              const SizedBox(height: 24),
              Text('Partidas', style: Theme.of(context).textTheme.titleMedium),
              for (final item in t.items)
                _TransferItemTile(
                  key: Key('transfer-item-${item.line}'),
                  item: item,
                  showCosts: showCosts,
                  error: failure != null && failure.line == item.line
                      ? failure.message
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TransferItemTile extends StatelessWidget {
  const _TransferItemTile({
    super.key,
    required this.item,
    required this.showCosts,
    this.error,
  });

  final TransferItem item;
  final bool showCosts;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final unit = item.unit;
    final colors = Theme.of(context).colorScheme;
    final received = item.receivedQuantity;
    final shortage = item.shortageQuantity;
    final sentCost = item.sentUnitCost;
    final shortageValue = item.shortageValue;
    final error = this.error;
    return Card(
      shape: error == null
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.error),
              borderRadius: BorderRadius.circular(12),
            ),
      child: ListTile(
        title: Text(
          '${item.line}. ${item.product.name} · ${item.variant.name} '
          '(${item.variant.sku})',
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                'Enviada ${unit.format(item.quantity)}',
                if (received != null) 'Recibida ${unit.format(received)}',
                if (shortage != null) 'Faltante ${unit.format(shortage)}',
              ].join(' · '),
              key: Key('transfer-item-${item.line}-quantities'),
            ),
            if (showCosts && (sentCost != null || shortageValue != null))
              Text(
                [
                  if (sentCost != null) 'Costo ${formatUnitCost(sentCost)}',
                  if (shortageValue != null)
                    'Valor del faltante ${formatMxn(shortageValue)}',
                ].join(' · '),
              ),
            if (error != null)
              Text(error, style: TextStyle(color: colors.error)),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label),
      subtitle: Text(value),
    );
  }
}
