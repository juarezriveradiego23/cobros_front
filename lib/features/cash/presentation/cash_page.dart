import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_movement_dialog.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/cash/presentation/close_session_dialog.dart';
import 'package:cobros_front/features/cash/presentation/open_session_form.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Caja (`/cash`): sin sesión, el último corte propio y abrir caja; con
/// sesión, sus cifras, entradas, retiros, corte y cierre (design §16.6).
class CashPage extends ConsumerWidget {
  const CashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(currentCashSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Caja')),
      body: switch (session) {
        AsyncData(:final value) =>
          value == null ? const _NoSessionView() : _SessionView(session: value),
        AsyncError(:final error) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                SalesFailure.from(error).message,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => ref.invalidate(currentCashSessionProvider),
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

class _NoSessionView extends ConsumerWidget {
  const _NoSessionView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final showLast =
        (user?.can('cash.close') ?? false) ||
        (user?.can('reports.cash') ?? false);
    final last = showLast ? ref.watch(lastClosedSessionProvider) : null;
    if (last case AsyncError(:final error)) {
      debugPrint('Último corte: ${SalesFailure.from(error).code}');
    }
    final lastSession = last?.value;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('No tienes la caja abierta'),
        const SizedBox(height: 12),
        if (lastSession != null) ...[
          _LastClosedCard(session: lastSession),
          const SizedBox(height: 12),
        ],
        const OpenSessionForm(),
      ],
    );
  }
}

class _LastClosedCard extends StatelessWidget {
  const _LastClosedCard({required this.session});

  final CashSessionView session;

  @override
  Widget build(BuildContext context) {
    final closedAt = session.closedAt;
    final difference = session.difference;
    return Card(
      key: const Key('cash-last-closed'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Último corte',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(session.cashRegister.name),
            Text('Apertura ${_dateFormat.format(session.openedAt.toLocal())}'),
            if (closedAt != null)
              Text('Cierre ${_dateFormat.format(closedAt.toLocal())}'),
            if (difference != null)
              Text(
                differenceLabel(difference),
                key: const Key('cash-last-difference'),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                key: const Key('cash-last-report'),
                onPressed: () => context.push('/cash/sessions/${session.id}'),
                child: const Text('Ver corte'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionView extends ConsumerWidget {
  const _SessionView({required this.session});

  final CashSessionView session;

  Future<void> _movement(
    BuildContext context,
    WidgetRef ref,
    CashMovementType type,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final movement = await CashMovementDialog.show(
      context,
      session: session,
      type: type,
    );
    if (movement == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${movement.type.label} de ${formatMxn(movement.amount)}',
        ),
      ),
    );
    ref.invalidate(currentCashSessionProvider);
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final outcome = await CloseSessionDialog.show(context, session: session);
    if (outcome case OperationSucceeded(:final result)) {
      ref
        ..invalidate(currentCashSessionProvider)
        ..invalidate(lastClosedSessionProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Caja cerrada')));
      router.go('/cash/sessions/${result.id}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(currentCashSessionProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            session.cashRegister.name,
            key: const Key('cash-register-name'),
            style: theme.textTheme.headlineSmall,
          ),
          Text('${session.branch.name} · ${session.warehouse.name}'),
          const SizedBox(height: 8),
          Text('Apertura ${_dateFormat.format(session.openedAt.toLocal())}'),
          Text('Fondo inicial ${formatMxn(session.openingFloat)}'),
          Text(
            'Ventas: ${session.salesCount} · ${formatMxn(session.salesTotal)}',
            key: const Key('cash-sales'),
          ),
          const SizedBox(height: 8),
          Text(
            'Efectivo esperado ${formatMxn(session.expectedCash)}',
            key: const Key('cash-expected'),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (user?.can('sales.create') ?? false)
                FilledButton.icon(
                  key: const Key('cash-pos'),
                  onPressed: () => context.push('/pos'),
                  icon: const Icon(Icons.point_of_sale_outlined),
                  label: const Text('Punto de venta'),
                ),
              if (user?.can('cash.movements') ?? false) ...[
                OutlinedButton.icon(
                  key: const Key('cash-deposit'),
                  onPressed: () =>
                      _movement(context, ref, CashMovementType.deposit),
                  icon: const Icon(Icons.add),
                  label: const Text('Entrada'),
                ),
                OutlinedButton.icon(
                  key: const Key('cash-withdrawal'),
                  onPressed: () =>
                      _movement(context, ref, CashMovementType.withdrawal),
                  icon: const Icon(Icons.remove),
                  label: const Text('Retiro'),
                ),
              ],
              OutlinedButton.icon(
                key: const Key('cash-report'),
                onPressed: () => context.push('/cash/sessions/${session.id}'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Ver corte'),
              ),
              if (user?.can('cash.close') ?? false)
                FilledButton.tonalIcon(
                  key: const Key('cash-close'),
                  onPressed: () => _close(context, ref),
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Cerrar caja'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
