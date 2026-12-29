import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_actions_bar.dart';

/// Venta terminada (`/pos/done/:saleId`): folio, total, pagos y cambio en
/// grande, avisos de existencia negativa, acciones del ticket y "Nueva
/// venta". Recibe el detalle por `extra`; si falta (recarga), lo pide.
class SaleCompletedPage extends ConsumerWidget {
  const SaleCompletedPage({super.key, required this.saleId, this.sale});

  final String saleId;
  final SaleDetail? sale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final given = sale;
    final detail = given == null ? ref.watch(saleDetailProvider(saleId)) : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Venta terminada'),
        automaticallyImplyLeading: false,
      ),
      body: switch ((given, detail)) {
        (final SaleDetail s, _) => _DoneView(sale: s),
        (_, AsyncData(:final value)) => _DoneView(sale: value),
        (_, AsyncError(:final error)) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(SalesFailure.from(error).message),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => context.go('/pos'),
                child: const Text('Nueva venta'),
              ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _DoneView extends StatelessWidget {
  const _DoneView({required this.sale});

  final SaleDetail sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCash = sale.payments.any((p) => p.method == PaymentMethod.cash);
    final negative = [
      for (final l in sale.lines)
        if (l.stockWarning) l,
    ];
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          sale.folio,
          key: const Key('sale-done-folio'),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Total ${formatMxn(sale.total)}',
          key: const Key('sale-done-total'),
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 12),
        for (final p in sale.payments)
          Text(
            '${p.methodName} ${formatMxn(p.tendered)}'
            '${p.reference == null ? '' : ' · ${maskReference(p.reference!)}'}',
            style: theme.textTheme.titleLarge,
          ),
        if (hasCash)
          Text(
            'Cambio ${formatMxn(sale.changeAmount)}',
            key: const Key('sale-done-change'),
            style: theme.textTheme.displaySmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        if (sale.balanceDue > Decimal.zero)
          Text('Saldo pendiente ${formatMxn(sale.balanceDue)}'),
        if (negative.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final l in negative)
            Text(
              'Existencia negativa: ${saleLineDescription(l)} (${l.sku})',
              style: TextStyle(color: theme.colorScheme.error),
            ),
        ],
        const SizedBox(height: 24),
        TicketActionsBar(
          content: buildTicketContent(sale),
          whatsappText: whatsappTicketText(sale),
        ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('sale-done-new'),
            onPressed: () => context.go('/pos'),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Nueva venta'),
          ),
        ),
      ],
    );
  }
}
