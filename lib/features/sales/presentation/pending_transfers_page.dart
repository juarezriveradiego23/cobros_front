import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Transferencias por verificar (`/payments/pending`): folio, fecha, caja,
/// monto y referencia, con "Verificar" y "Rechazar" (con motivo).
class PendingTransfersPage extends ConsumerStatefulWidget {
  const PendingTransfersPage({super.key});

  @override
  ConsumerState<PendingTransfersPage> createState() =>
      _PendingTransfersPageState();
}

class _PendingTransfersPageState extends ConsumerState<PendingTransfersPage> {
  static const int _pageSize = 20;

  final List<PendingTransfer> _items = [];
  int _page = 0;
  int _total = 0;
  bool _loading = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    _generation++;
    _items.clear();
    _page = 0;
    _total = 0;
    _loading = false;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(paymentsApiProvider)
          .pendingTransfers(page: _page + 1, pageSize: _pageSize);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = SalesFailure.from(e).message;
      });
    }
  }

  Future<void> _decide(PendingTransfer transfer, {required bool verify}) async {
    final messenger = ScaffoldMessenger.of(context);
    String? reason;
    if (!verify) {
      reason = await showDialog<String>(
        context: context,
        builder: (_) => const _RejectReasonDialog(),
      );
      if (reason == null || !mounted) return;
    }
    final api = ref.read(paymentsApiProvider);
    final label = '${transfer.folio} · ${formatMxn(transfer.amount)}';
    final outcome = await ConfirmOperationDialog.show<PaymentDecisionView>(
      context,
      title: verify ? 'Verificar transferencia' : 'Rechazar transferencia',
      summary: Text(
        verify
            ? 'Confirma que recibiste $label (${transfer.reference ?? 'sin referencia'}).'
            : 'Rechazar $label: $reason',
      ),
      confirmLabel: verify ? 'Verificar' : 'Rechazar',
      failureFrom: SalesFailure.from,
      run: (key) => verify
          ? api.verify(transfer.id, idempotencyKey: key)
          : api.reject(transfer.id, reason: reason!, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded(:final result):
        messenger.showSnackBar(
          SnackBar(content: Text('${result.folio}: ${result.status.label}')),
        );
        await _reload();
      case OperationFailed(:final failure):
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        await _reload();
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final canReadSales =
        ref.watch(currentUserProvider)?.can('sales.read') ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Transferencias por verificar')),
      body: _buildList(canReadSales),
    );
  }

  Widget _buildList(bool canReadSales) {
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _reload,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        );
      }
      return const Center(child: Text('No hay transferencias por verificar'));
    }
    final hasMore = _items.length < _total;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _items.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      key: const Key('transfers-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final t = _items[index];
        return ListTile(
          key: Key('transfer-row-${t.id}'),
          title: Text('${t.folio} · ${formatMxn(t.amount)}'),
          subtitle: Text(
            '${_dateFormat.format(t.createdAt.toLocal())} · '
            '${t.cashRegisterName} · ${t.cashier.username} · '
            'Referencia ${t.reference ?? '—'}',
          ),
          onTap: canReadSales ? () => context.push('/sales/${t.saleId}') : null,
          trailing: Wrap(
            spacing: 8,
            children: [
              TextButton(
                key: Key('transfer-reject-${t.id}'),
                onPressed: () => _decide(t, verify: false),
                child: const Text('Rechazar'),
              ),
              FilledButton(
                key: Key('transfer-verify-${t.id}'),
                onPressed: () => _decide(t, verify: true),
                child: const Text('Verificar'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RejectReasonDialog extends StatefulWidget {
  const _RejectReasonDialog();

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason.text.trim();
    return AlertDialog(
      title: const Text('Motivo del rechazo'),
      content: SizedBox(
        width: 380,
        child: TextField(
          key: const Key('transfer-reject-reason'),
          controller: _reason,
          autofocus: true,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Motivo'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('transfer-reject-next'),
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.of(context).pop(reason),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}
