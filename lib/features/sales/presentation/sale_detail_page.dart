import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/cancel_sale_dialog.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_actions_bar.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_preview.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Detalle de una venta (`/sales/:id`): partidas, pagos con su estado,
/// desglose, autorizaciones, cancelación, vista previa y acciones del ticket.
/// "Cancelar venta" solo si está completada y su sesión sigue abierta; tras
/// cancelar muestra el detalle devuelto (el PDF se vuelve a generar).
class SaleDetailPage extends ConsumerStatefulWidget {
  const SaleDetailPage({super.key, required this.saleId});

  final String saleId;

  @override
  ConsumerState<SaleDetailPage> createState() => _SaleDetailPageState();
}

class _SaleDetailPageState extends ConsumerState<SaleDetailPage> {
  /// Detalle devuelto por la cancelación.
  SaleDetail? _cancelled;

  Future<void> _cancel(SaleDetail sale) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await CancelSaleDialog.show(context, sale: sale);
    if (result == null || !mounted) return;
    setState(() => _cancelled = result);
    messenger.showSnackBar(
      SnackBar(content: Text('Venta ${result.folio} cancelada')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(saleDetailProvider(widget.saleId));
    final sale = _cancelled ?? detail.value;
    return Scaffold(
      appBar: AppBar(title: Text(sale?.folio ?? 'Venta')),
      body: sale != null
          ? _DetailView(sale: sale, onCancel: () => _cancel(sale))
          : switch (detail) {
              AsyncError(:final error) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(SalesFailure.from(error).message),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          ref.invalidate(saleDetailProvider(widget.saleId)),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
    );
  }
}

class _DetailView extends StatelessWidget {
  const _DetailView({required this.sale, required this.onCancel});

  final SaleDetail sale;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final authorization = sale.discountAuthorization;
    final cancellation = sale.cancellation;
    final canCancel = !sale.isCancelled && sale.cashSessionOpen;
    Widget amountRow(String label, String value, {TextStyle? style}) => Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(sale.folio, style: theme.textTheme.headlineSmall),
            DocumentStatusChip(
              key: const Key('sale-status'),
              label: sale.status.label,
              highlight: !sale.isCancelled,
            ),
          ],
        ),
        Text(
          '${_dateFormat.format(sale.createdAt.toLocal())} · '
          '${sale.cashRegister.name} · ${sale.cashier.displayName}',
        ),
        Text('${sale.branch.name} · ${sale.warehouse.name}'),
        if (cancellation != null) ...[
          const SizedBox(height: 8),
          Text(
            'Cancelada el ${_dateFormat.format(cancellation.cancelledAt.toLocal())} '
            'por ${cancellation.cancelledBy.username} (autorizó '
            '${cancellation.authorizedBy.username}): ${cancellation.reason}',
            key: const Key('sale-cancellation'),
            style: TextStyle(color: colors.error),
          ),
        ],
        const Divider(height: 24),
        for (final l in sale.lines)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(saleLineLabel(l)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l.sku} · ${formatMxn(l.unitPrice)} c/u'
                  '${l.lineDiscount == null ? '' : ' · Descuento ${formatMxn(l.lineDiscount!.amount)}'}'
                  '${l.stockWarning ? ' · Existencia negativa' : ''}',
                ),
                // Solo con inventory.read_costs (la API manda costStatus).
                if (l.costStatus case final status?)
                  Text(
                    status == LineCostStatus.cancelled
                        ? 'Sin costo (venta cancelada)'
                        : status.isPending || l.unitCost == null
                        ? 'Costo pendiente'
                        : 'Costo ${formatUnitCost(l.unitCost!)}'
                              '${status == LineCostStatus.resolved ? ' (resuelto)' : ''}',
                    key: Key('sale-line-cost-${l.line}'),
                    style: status.isPending
                        ? TextStyle(color: colors.tertiary)
                        : null,
                  ),
              ],
            ),
            trailing: Text(formatMxn(l.totalAmount)),
          ),
        const Divider(height: 24),
        amountRow('Subtotal', formatMxn(sale.subtotal)),
        if (sale.discountTotal > Decimal.zero)
          amountRow('Descuentos', '-${formatMxn(sale.discountTotal)}'),
        Text('Precios con IVA incluido', style: theme.textTheme.bodySmall),
        for (final d in sale.taxDetails)
          Text(taxDetailText(d), style: theme.textTheme.bodySmall),
        amountRow(
          'Total',
          formatMxn(sale.total),
          style: theme.textTheme.titleLarge,
        ),
        const Divider(height: 24),
        for (final p in sale.payments)
          ListTile(
            key: Key('sale-payment-${p.line}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${p.methodName} ${formatMxn(p.tendered)}'
              '${p.reference == null ? '' : ' · ${maskReference(p.reference!)}'}',
            ),
            trailing: Text(p.status.label),
          ),
        if (sale.refunds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Reembolsos', style: theme.textTheme.titleSmall),
          for (final r in sale.refunds)
            ListTile(
              key: Key('sale-refund-${r.paymentLine}'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${r.method.label} ${formatMxn(r.amount)}'
                '${r.completionMethod == null ? '' : ' · devuelto por ${r.completionMethod!.label.toLowerCase()}'}',
              ),
              subtitle: r.rejectionReason == null
                  ? null
                  : Text('No procede: ${r.rejectionReason}'),
              trailing: Text(
                refundStatusText(r),
                style: r.status == RefundStatus.pending
                    ? TextStyle(color: colors.tertiary)
                    : null,
              ),
            ),
        ],
        if (sale.changeAmount > Decimal.zero)
          amountRow('Cambio', formatMxn(sale.changeAmount)),
        if (sale.balanceDue > Decimal.zero)
          amountRow('Saldo pendiente', formatMxn(sale.balanceDue)),
        if (authorization != null)
          Text(
            'Descuento de ${authorization.maxDiscountPercent.toStringAsFixed(2)} % '
            'autorizado por ${authorization.authorizedBy.username} (límite '
            '${authorization.limitPercent.toStringAsFixed(2)} %)',
          ),
        const SizedBox(height: 16),
        TicketActionsBar(
          content: buildTicketContent(sale),
          whatsappText: whatsappTicketText(sale),
        ),
        if (canCancel) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('sale-cancel'),
              onPressed: onCancel,
              icon: const Icon(Icons.block),
              label: const Text('Cancelar venta'),
              style: OutlinedButton.styleFrom(foregroundColor: colors.error),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.topLeft,
          child: TicketPreview(content: buildTicketContent(sale)),
        ),
      ],
    );
  }
}
