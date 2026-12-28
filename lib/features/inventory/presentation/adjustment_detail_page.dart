import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Dirección de una partida: la guardada o la del motivo; `null` en un conteo
/// que aún no se aplica.
StockDirection? _directionOf(AdjustmentItem item, AdjustmentReason reason) =>
    item.direction ??
    switch (reason) {
      AdjustmentReason.initialStock => StockDirection.inbound,
      AdjustmentReason.shrinkage ||
      AdjustmentReason.damage ||
      AdjustmentReason.expiry => StockDirection.outbound,
      _ => null,
    };

/// Detalle de un ajuste (`/inventory/adjustments/:id`) con "Editar",
/// "Cancelar" y "Aplicar" mientras está en borrador (con
/// `inventory.adjust`). Un error con partida la marca en rojo.
class AdjustmentDetailPage extends ConsumerStatefulWidget {
  const AdjustmentDetailPage({super.key, required this.adjustmentId});

  final String adjustmentId;

  @override
  ConsumerState<AdjustmentDetailPage> createState() =>
      _AdjustmentDetailPageState();
}

class _AdjustmentDetailPageState extends ConsumerState<AdjustmentDetailPage> {
  bool _busy = false;
  InventoryFailure? _failure;

  void _refresh() =>
      ref.invalidate(adjustmentDetailProvider(widget.adjustmentId));

  Future<void> _edit() async {
    final saved = await context.push<bool>(
      '/inventory/adjustments/${widget.adjustmentId}/edit',
    );
    if (saved == true && mounted) {
      setState(() => _failure = null);
      _refresh();
    }
  }

  Future<void> _cancel(AdjustmentDetail a) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar ajuste'),
        content: Text(
          'El ajuste ${a.folio} quedará cancelado y no moverá existencias.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            key: const Key('adjustment-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancelar ajuste'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(adjustmentsApiProvider).cancel(a.id);
      messenger.showSnackBar(const SnackBar(content: Text('Ajuste cancelado')));
      _refresh();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply(AdjustmentDetail a) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(adjustmentsApiProvider);
    final outcome = await ConfirmOperationDialog.show(
      context,
      title: 'Aplicar ${a.folio}',
      summary: _ApplySummary(adjustment: a),
      confirmLabel: 'Aplicar',
      run: (key) => api.apply(a.id, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded():
        setState(() => _failure = null);
        messenger.showSnackBar(
          SnackBar(content: Text('Ajuste ${a.folio} aplicado')),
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
    final canAdjust = me?.can('inventory.adjust') ?? false;
    final showCosts = me?.can('inventory.read_costs') ?? false;
    final detail = ref.watch(adjustmentDetailProvider(widget.adjustmentId));

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del ajuste')),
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
        data: (a) {
          final failure = _failure;
          final isDraft = a.status == AdjustmentStatus.draft;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                a.folio,
                key: const Key('adjustment-folio'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: DocumentStatusChip(
                  key: const Key('adjustment-status'),
                  label: a.status.label,
                  highlight: isDraft,
                ),
              ),
              _Field('Almacén', a.warehouse.label),
              _Field('Motivo', a.reason.label),
              if (a.notes != null) _Field('Notas', a.notes!),
              _Field('Creado', _when(a.createdAt, a.createdBy)),
              if (a.appliedAt != null)
                _Field('Aplicado', _when(a.appliedAt!, a.appliedBy)),
              if (a.cancelledAt != null)
                _Field('Cancelado', _when(a.cancelledAt!, a.cancelledBy)),
              if (isDraft && canAdjust) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      key: const Key('adjustment-apply'),
                      onPressed: _busy ? null : () => _apply(a),
                      icon: const Icon(Icons.check),
                      label: const Text('Aplicar'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('adjustment-edit'),
                      onPressed: _busy ? null : _edit,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar'),
                    ),
                    TextButton.icon(
                      key: const Key('adjustment-cancel'),
                      onPressed: _busy ? null : () => _cancel(a),
                      icon: const Icon(Icons.close),
                      label: const Text('Cancelar'),
                    ),
                  ],
                ),
              ],
              if (failure != null && failure.line == null) ...[
                const SizedBox(height: 8),
                Text(
                  failure.message,
                  key: const Key('adjustment-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              Text('Partidas', style: Theme.of(context).textTheme.titleMedium),
              for (final item in a.items)
                _AdjustmentItemTile(
                  key: Key('adjustment-item-${item.line}'),
                  item: item,
                  reason: a.reason,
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

String _when(DateTime at, ActorRef? by) =>
    '${_dateFormat.format(at.toLocal())} · ${by?.username ?? 'Sistema'}';

/// Resumen del diálogo de aplicar: partidas, entradas y salidas.
class _ApplySummary extends StatelessWidget {
  const _ApplySummary({required this.adjustment});

  final AdjustmentDetail adjustment;

  @override
  Widget build(BuildContext context) {
    final items = adjustment.items;
    final directions = [
      for (final i in items) _directionOf(i, adjustment.reason),
    ];
    final inbound = directions.where((d) => d == StockDirection.inbound);
    final outbound = directions.where((d) => d == StockDirection.outbound);
    final counted = directions.where((d) => d == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${items.length} ${items.length == 1 ? 'partida' : 'partidas'} · '
          '${inbound.length} de entrada · ${outbound.length} de salida',
          key: const Key('apply-summary'),
        ),
        if (counted > 0)
          Text(
            '$counted por conteo: la diferencia con la existencia se calcula '
            'al aplicar.',
          ),
        const SizedBox(height: 8),
        const Text('Las existencias cambian al confirmar.'),
      ],
    );
  }
}

class _AdjustmentItemTile extends StatelessWidget {
  const _AdjustmentItemTile({
    super.key,
    required this.item,
    required this.reason,
    required this.showCosts,
    this.error,
  });

  final AdjustmentItem item;
  final AdjustmentReason reason;
  final bool showCosts;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final unit = item.unit;
    final colors = Theme.of(context).colorScheme;
    final error = this.error;
    final unitCost = item.unitCost;
    final appliedCost = item.appliedUnitCost;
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
              _quantities(unit),
              key: Key('adjustment-item-${item.line}-quantities'),
            ),
            if (showCosts && (unitCost != null || appliedCost != null))
              Text(
                [
                  if (unitCost != null) 'Costo ${formatUnitCost(unitCost)}',
                  if (appliedCost != null)
                    'Costo aplicado ${formatUnitCost(appliedCost)}',
                ].join(' · '),
              ),
            if (error != null)
              Text(
                error,
                key: Key('adjustment-item-${item.line}-error'),
                style: TextStyle(color: colors.error),
              ),
          ],
        ),
      ),
    );
  }

  String _quantities(StockUnit unit) {
    String q(Decimal value) => unit.format(value);
    final parts = <String>[];
    final counted = item.countedQuantity;
    if (reason.usesCountedQuantity) {
      final expected = item.expectedQuantity;
      final difference = item.difference;
      if (expected != null) parts.add('Esperada ${q(expected)}');
      if (counted != null) parts.add('Contada ${q(counted)}');
      if (difference != null) {
        parts.add(
          'Diferencia ${difference > Decimal.zero ? '+' : ''}${q(difference)}',
        );
      }
      final current = item.currentOnHand;
      if (current != null) parts.add('Existencia actual ${q(current)}');
    } else {
      final quantity = item.quantity;
      if (quantity != null) parts.add('Cantidad ${q(quantity)}');
      final direction = _directionOf(item, reason);
      if (direction != null) parts.add(direction.label);
    }
    final after = item.onHandAfter;
    if (after != null) parts.add('Existencia después ${q(after)}');
    return parts.join(' · ');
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
