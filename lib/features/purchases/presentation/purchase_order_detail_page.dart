import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/domain/purchase_permissions.dart';
import 'package:cobros_front/features/purchases/presentation/purchase_orders_list_page.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/purchase_history_view.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/purchase_order_actions_bar.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/purchase_totals_view.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/reason_dialog.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Aviso tras un 409 `purchase_order_changed` al autorizar.
const String purchaseOrderChangedNotice =
    'La orden cambió; revísala antes de autorizar';

String _when(DateTime at, ActorRef? by) =>
    '${_dateFormat.format(at.toLocal())} · ${by?.username ?? 'Sistema'}';

/// Detalle de la orden de compra (`/purchases/:id`): cabecera, partidas,
/// totales con IVA por tasa, historial y recepciones, con las acciones según
/// el estado y los permisos (design de compras §15.3) y el PDF y WhatsApp
/// con `inventory.read_costs`.
class PurchaseOrderDetailPage extends ConsumerStatefulWidget {
  const PurchaseOrderDetailPage({super.key, required this.purchaseOrderId});

  final String purchaseOrderId;

  @override
  ConsumerState<PurchaseOrderDetailPage> createState() =>
      _PurchaseOrderDetailPageState();
}

class _PurchaseOrderDetailPageState
    extends ConsumerState<PurchaseOrderDetailPage> {
  bool _busy = false;
  InventoryFailure? _failure;

  String get _id => widget.purchaseOrderId;

  void _refresh() => ref.invalidate(purchaseOrderDetailProvider(_id));

  Future<void> _edit() async {
    final saved = await context.push<bool>('/purchases/$_id/edit');
    if (saved == true && mounted) {
      setState(() => _failure = null);
      _refresh();
    }
  }

  Future<void> _receive() async {
    final received = await context.push<bool>('/purchases/$_id/receive');
    if (received == true && mounted) {
      setState(() => _failure = null);
      _refresh();
    }
  }

  /// Corre un comando con [ConfirmOperationDialog] y recarga el detalle.
  Future<void> _command({
    required String title,
    required Widget summary,
    required String confirmLabel,
    required String done,
    required Future<PurchaseOrderDetail> Function(String key) run,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final outcome = await ConfirmOperationDialog.show<PurchaseOrderDetail>(
      context,
      title: title,
      summary: summary,
      confirmLabel: confirmLabel,
      failureFrom: PurchaseFailure.from,
      run: run,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case OperationSucceeded():
        setState(() => _failure = null);
        messenger.showSnackBar(SnackBar(content: Text(done)));
        _refresh();
      case OperationFailed(:final failure):
        if (failure.code == 'purchase_order_changed') {
          setState(() => _failure = null);
          messenger.showSnackBar(
            const SnackBar(content: Text(purchaseOrderChangedNotice)),
          );
          _refresh();
          return;
        }
        setState(() => _failure = failure);
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        if (failure.code == 'invalid_document_state') _refresh();
      case OperationCancelled():
        break;
    }
  }

  Future<void> _authorize(PurchaseOrderDetail d) {
    final api = ref.read(purchasesApiProvider);
    final version = d.version;
    final total = d.totals?.total;
    return _command(
      title: 'Autorizar ${d.folio}',
      summary: Column(
        key: const Key('authorize-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Proveedor: ${d.supplier.displayName}'),
          Text(
            '${d.items.length} '
            '${d.items.length == 1 ? 'partida' : 'partidas'}'
            '${total == null ? '' : ' · Total ${formatMxn(total)}'}',
          ),
          Text('Versión revisada: $version'),
        ],
      ),
      confirmLabel: 'Autorizar',
      done: 'Orden ${d.folio} autorizada',
      run: (key) => api.authorize(d.id, version, idempotencyKey: key),
    );
  }

  Future<void> _closeOrCancel(
    PurchaseOrderDetail d, {
    required bool close,
  }) async {
    final reason = await ReasonDialog.show(
      context,
      title: close ? 'Cerrar ${d.folio}' : 'Cancelar ${d.folio}',
      message: close
          ? 'Lo pendiente quedará como no recibido.'
          : 'La orden quedará cancelada y no moverá existencias.',
    );
    if (reason == null || !mounted) return;
    final api = ref.read(purchasesApiProvider);
    await _command(
      title: close ? 'Cerrar ${d.folio}' : 'Cancelar ${d.folio}',
      summary: Text('Motivo: $reason', key: const Key('reason-summary')),
      confirmLabel: close ? 'Cerrar orden' : 'Cancelar orden',
      done: close ? 'Orden ${d.folio} cerrada' : 'Orden ${d.folio} cancelada',
      run: (key) => close
          ? api.close(d.id, reason, idempotencyKey: key)
          : api.cancel(d.id, reason, idempotencyKey: key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final permissions = me?.permissions ?? const <String>{};
    final detail = ref.watch(purchaseOrderDetailProvider(_id));

    return Scaffold(
      appBar: AppBar(title: const Text('Orden de compra')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(PurchaseFailure.from(e).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _refresh,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (d) => _buildDetail(d, permissions),
      ),
    );
  }

  Widget _buildDetail(PurchaseOrderDetail d, Set<String> permissions) {
    bool can(String p) => permissions.contains(p);
    final colors = Theme.of(context).colorScheme;
    final showCosts = can('inventory.read_costs') && d.showsCosts;
    final failure = _failure;
    final supplier = d.supplier;
    final status = d.status;
    final actions = <Widget>[
      if (status == PurchaseOrderStatus.draft &&
          canEditPurchaseDraft(permissions))
        OutlinedButton.icon(
          key: const Key('purchase-edit'),
          onPressed: _busy ? null : _edit,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Editar'),
        ),
      if (status == PurchaseOrderStatus.draft &&
          can('purchases.approve') &&
          can('inventory.read_costs'))
        FilledButton.icon(
          key: const Key('purchase-authorize'),
          onPressed: _busy ? null : () => _authorize(d),
          icon: const Icon(Icons.verified_outlined),
          label: const Text('Autorizar'),
        ),
      if (status.isReceivable && can('purchases.receive'))
        FilledButton.icon(
          key: const Key('purchase-receive'),
          onPressed: _busy ? null : _receive,
          icon: const Icon(Icons.move_to_inbox_outlined),
          label: const Text('Recibir'),
        ),
      if (status == PurchaseOrderStatus.partiallyReceived &&
          can('purchases.cancel'))
        OutlinedButton.icon(
          key: const Key('purchase-close'),
          onPressed: _busy ? null : () => _closeOrCancel(d, close: true),
          icon: const Icon(Icons.done_all),
          label: const Text('Cerrar'),
        ),
      if ((status == PurchaseOrderStatus.draft ||
              status == PurchaseOrderStatus.authorized) &&
          can('purchases.cancel'))
        TextButton.icon(
          key: const Key('purchase-cancel'),
          onPressed: _busy ? null : () => _closeOrCancel(d, close: false),
          icon: const Icon(Icons.close),
          label: const Text('Cancelar'),
        ),
    ];
    final totals = d.totals;
    final expected = d.expectedDate;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          d.folio,
          key: const Key('purchase-folio'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            DocumentStatusChip(
              key: const Key('purchase-status'),
              label: status.label,
              highlight: isOpenPurchaseStatus(status),
            ),
            if (d.origin == PurchaseOrderOrigin.direct)
              Chip(
                label: Text(d.origin.label),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        _Field(
          'Proveedor',
          [
            supplier.legalName,
            if (supplier.phone case final phone?) 'Tel. $phone',
            if (!supplier.isActive) 'Inactivo',
          ].join(' · '),
        ),
        _Field('Almacén', '${d.warehouse.label} · ${d.branch.name}'),
        _Field('Creada', _when(d.createdAt, d.createdBy)),
        if (d.authorizedAt case final at?)
          _Field('Autorizada', _when(at, d.authorizedBy)),
        if (d.receivedAt case final at?)
          _Field('Recibida', _dateFormat.format(at.toLocal())),
        if (d.closedAt case final at?)
          _Field(
            'Cerrada',
            '${_when(at, d.closedBy)}'
                '${d.closeReason == null ? '' : ' · ${d.closeReason}'}',
          ),
        if (d.cancelledAt case final at?)
          _Field(
            'Cancelada',
            '${_when(at, d.cancelledBy)}'
                '${d.cancelReason == null ? '' : ' · ${d.cancelReason}'}',
          ),
        if (expected != null) _Field('Fecha esperada', formatDayText(expected)),
        if (d.notes case final notes?) _Field('Notas', notes),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: actions),
        ],
        if (failure != null && failure.line == null) ...[
          const SizedBox(height: 8),
          Text(
            failure.message,
            key: const Key('purchase-error'),
            style: TextStyle(color: colors.error),
          ),
        ],
        if (showCosts) ...[
          const SizedBox(height: 12),
          PurchaseOrderActionsBar(detail: d),
        ],
        const SizedBox(height: 24),
        Text('Partidas', style: Theme.of(context).textTheme.titleMedium),
        for (final item in d.items)
          _PurchaseItemTile(
            key: Key('purchase-item-${item.line}'),
            item: item,
            closed: status == PurchaseOrderStatus.closed,
            showCosts: showCosts,
            error: failure != null && failure.line == item.line
                ? failure.message
                : null,
          ),
        if (showCosts && totals != null) ...[
          const SizedBox(height: 12),
          PurchaseTotalsView.fromTotals(totals),
        ],
        const SizedBox(height: 24),
        Text('Historial', style: Theme.of(context).textTheme.titleMedium),
        PurchaseHistoryView(history: d.history),
        const SizedBox(height: 24),
        Text('Recepciones', style: Theme.of(context).textTheme.titleMedium),
        if (d.receipts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin recepciones'),
          ),
        for (final r in d.receipts)
          _ReceiptCard(
            key: Key('purchase-receipt-${r.id}'),
            receipt: r,
            items: d.items,
            showCosts: showCosts,
          ),
      ],
    );
  }
}

class _PurchaseItemTile extends StatelessWidget {
  const _PurchaseItemTile({
    super.key,
    required this.item,
    required this.closed,
    required this.showCosts,
    this.error,
  });

  final PurchaseItemView item;
  final bool closed;
  final bool showCosts;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final unit = item.unit;
    final colors = Theme.of(context).colorScheme;
    final notReceived = item.notReceivedQuantity;
    final unitCost = item.unitCost;
    final net = item.netAmount;
    final error = this.error;
    return Card(
      shape: error == null
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.error),
              borderRadius: BorderRadius.circular(12),
            ),
      child: ListTile(
        title: Row(
          children: [
            Expanded(
              child: Text('${item.line}. ${item.description} (${item.sku})'),
            ),
            if (!item.isActive)
              Chip(
                key: Key('purchase-item-${item.line}-inactive'),
                label: const Text('Inactivo'),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                'Pedida ${unit.format(item.quantity)}',
                'Recibida ${unit.format(item.receivedQuantity)}',
                'Pendiente ${unit.format(item.pendingQuantity)}',
                if (closed && notReceived != null)
                  'No recibida ${unit.format(notReceived)}',
              ].join(' · '),
              key: Key('purchase-item-${item.line}-quantities'),
            ),
            if (showCosts && unitCost != null)
              Text(
                [
                  'Costo ${formatUnitCost(unitCost)}',
                  item.taxProfile.label,
                  if (item.discount != null)
                    'Descuento ${purchaseDiscountText(item.discount)}',
                  if (net != null) 'Importe ${formatMxn(net)}',
                ].join(' · '),
                key: Key('purchase-item-${item.line}-costs'),
              ),
            if (error != null)
              Text(error, style: TextStyle(color: colors.error)),
          ],
        ),
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({
    super.key,
    required this.receipt,
    required this.items,
    required this.showCosts,
  });

  final GoodsReceiptView receipt;
  final List<PurchaseItemView> items;
  final bool showCosts;

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final byId = {for (final i in items) i.id: i};
    final invoice = r.invoiceFolio;
    final invoiceDate = r.invoiceDate;
    final totals = r.totals;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.folio, style: Theme.of(context).textTheme.titleSmall),
            Text(
              'Recibida el ${formatDayText(r.receivedOn)} · '
              '${r.createdBy.username}',
            ),
            Text(
              invoice == null
                  ? 'Sin factura'
                  : 'Factura $invoice'
                        '${invoiceDate == null ? '' : ' del ${formatDayText(invoiceDate)}'}',
            ),
            Text(
              [
                if (r.paymentTerms == PaymentTerms.credit)
                  'Crédito ${r.creditDays ?? 0} días'
                else
                  r.paymentTerms.label,
                if (r.dueDate case final due?) 'vence ${formatDayText(due)}',
                r.paymentStatus.label,
              ].join(' · '),
            ),
            for (final ri in r.items)
              Text(
                [
                  '${ri.line}. ${byId[ri.itemId]?.description ?? ''}',
                  byId[ri.itemId]?.unit.format(ri.quantity) ??
                      formatQuantity(ri.quantity, 0),
                  if (showCosts && ri.netAmount != null)
                    'Importe ${formatMxn(ri.netAmount!)}',
                ].join(' · '),
              ),
            if (showCosts && totals != null)
              Align(
                alignment: Alignment.centerRight,
                child: PurchaseTotalsView.fromTotals(
                  totals,
                  keyPrefix: 'receipt-${r.id}-totals',
                ),
              ),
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
