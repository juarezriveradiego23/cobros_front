import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/presentation/complete_refund_dialog.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Reembolsos de ventas canceladas (`/refunds`, `payments.refund`) con
/// filtro de estado: los pendientes (los más viejos primero) tienen
/// "Completar" y "No procede". Cada decisión pasa por
/// `ConfirmOperationDialog` (una clave por confirmación).
class RefundsPage extends ConsumerStatefulWidget {
  const RefundsPage({super.key});

  @override
  ConsumerState<RefundsPage> createState() => _RefundsPageState();
}

class _RefundsPageState extends ConsumerState<RefundsPage> {
  static const int _pageSize = 20;

  RefundStatus _status = RefundStatus.pending;
  final List<RefundRow> _items = [];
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
          .read(refundsApiProvider)
          .list(status: _status, page: _page + 1, pageSize: _pageSize);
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

  Future<void> _complete(RefundRow refund) async {
    final completion = await CompleteRefundDialog.show(context, refund: refund);
    if (completion == null || !mounted) return;
    final reference = completion.reference;
    await _decide(
      refund,
      title: 'Completar reembolso',
      summary:
          'Devolviste ${formatMxn(refund.amount)} de ${refund.folio} por '
          '${completion.method.label.toLowerCase()}'
          '${reference == null ? '' : ' (${maskReference(reference)})'}.',
      confirmLabel: 'Completar',
      run: (key) => ref
          .read(refundsApiProvider)
          .complete(
            refund.id,
            method: completion.method,
            reference: reference,
            notes: completion.notes,
            idempotencyKey: key,
          ),
    );
  }

  Future<void> _reject(RefundRow refund) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RejectRefundDialog(),
    );
    if (reason == null || !mounted) return;
    await _decide(
      refund,
      title: 'Reembolso no procede',
      summary:
          '${refund.folio} · ${formatMxn(refund.amount)} no se devolverá: '
          '$reason',
      confirmLabel: 'No procede',
      run: (key) => ref
          .read(refundsApiProvider)
          .reject(refund.id, reason: reason, idempotencyKey: key),
    );
  }

  Future<void> _decide(
    RefundRow refund, {
    required String title,
    required String summary,
    required String confirmLabel,
    required Future<RefundRow> Function(String key) run,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ConfirmOperationDialog.show<RefundRow>(
      context,
      title: title,
      summary: Text(summary),
      confirmLabel: confirmLabel,
      failureFrom: SalesFailure.from,
      run: run,
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded(:final result):
        messenger.showSnackBar(
          SnackBar(
            content: Text('Reembolso ${result.folio}: ${result.status.label}'),
          ),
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
      appBar: AppBar(title: const Text('Reembolsos')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SegmentedButton<RefundStatus>(
              key: const Key('refunds-status'),
              segments: [
                for (final s in RefundStatus.values)
                  ButtonSegment(
                    value: s,
                    label: Text(switch (s) {
                      RefundStatus.pending => 'Pendientes',
                      RefundStatus.completed => 'Completados',
                      RefundStatus.rejected => 'No procede',
                    }, key: Key('refunds-status-${s.apiValue}')),
                  ),
              ],
              selected: {_status},
              onSelectionChanged: (value) {
                setState(() => _status = value.single);
                _reload();
              },
            ),
          ),
          Expanded(child: _buildList(canReadSales)),
        ],
      ),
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
      return Center(
        child: Text(
          _status == RefundStatus.pending
              ? 'No hay reembolsos pendientes'
              : 'No hay reembolsos',
        ),
      );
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
                      key: const Key('refunds-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final r = _items[index];
        final pending = r.status == RefundStatus.pending;
        return ListTile(
          key: Key('refund-row-${r.id}'),
          title: Text(
            '${r.folio} · ${formatMxn(r.amount)} · ${r.method.label}',
          ),
          subtitle: Text(
            '${_dateFormat.format(r.createdAt.toLocal())} · '
            '${r.cashRegisterName} · ${refundStatusText(r)}\n'
            '${paymentReferenceText(r)}\n'
            'Motivo: ${r.reason}',
          ),
          isThreeLine: true,
          onTap: canReadSales ? () => context.push('/sales/${r.saleId}') : null,
          trailing: pending
              ? Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: Key('refund-reject-${r.id}'),
                      onPressed: () => _reject(r),
                      child: const Text('No procede'),
                    ),
                    FilledButton(
                      key: Key('refund-complete-${r.id}'),
                      onPressed: () => _complete(r),
                      child: const Text('Completar'),
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }
}
