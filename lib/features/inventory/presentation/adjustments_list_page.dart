import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Chip de estado de un documento; [highlight] lo pinta con el color
/// primario (borrador o enviado: falta una acción).
class DocumentStatusChip extends StatelessWidget {
  const DocumentStatusChip({
    super.key,
    required this.label,
    this.highlight = false,
  });

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = highlight ? colors.primary : colors.outline;
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color),
    );
  }
}

/// Ajustes (`/inventory/adjustments`) con filtros de estado, almacén y
/// motivo, "Cargar más" y "Nuevo ajuste" (con `inventory.adjust`).
class AdjustmentsListPage extends ConsumerStatefulWidget {
  const AdjustmentsListPage({super.key});

  @override
  ConsumerState<AdjustmentsListPage> createState() =>
      _AdjustmentsListPageState();
}

class _AdjustmentsListPageState extends ConsumerState<AdjustmentsListPage> {
  static const int _pageSize = 20;

  final List<AdjustmentSummary> _items = [];
  AdjustmentStatus? _status;
  String? _warehouseId;
  AdjustmentReason? _reason;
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
          .read(adjustmentsApiProvider)
          .list(
            warehouseId: _warehouseId,
            status: _status,
            reason: _reason,
            page: _page + 1,
            pageSize: _pageSize,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      final message = InventoryFailure.from(e).message;
      setState(() {
        _loading = false;
        _error = message;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _open(String id) async {
    await context.push<Object?>('/inventory/adjustments/$id');
    if (mounted) await _reload();
  }

  /// El alta vuelve con el id del borrador: se abre su detalle.
  Future<void> _create() async {
    final id = await context.push<String>('/inventory/adjustments/new');
    if (!mounted) return;
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canAdjust = user?.can('inventory.adjust') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      floatingActionButton: canAdjust
          ? FloatingActionButton.extended(
              key: const Key('adjustments-new'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo ajuste'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<AdjustmentStatus?>(
                  key: const Key('adjustments-status'),
                  value: _status,
                  hint: const Text('Todos los estados'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los estados'),
                    ),
                    for (final s in AdjustmentStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (value) {
                    setState(() => _status = value);
                    _reload();
                  },
                ),
                WarehouseDropdown(
                  key: const Key('adjustments-warehouse'),
                  value: _warehouseId,
                  allLabel: 'Todos los almacenes',
                  onChanged: (value) {
                    setState(() => _warehouseId = value);
                    _reload();
                  },
                ),
                DropdownButton<AdjustmentReason?>(
                  key: const Key('adjustments-reason'),
                  value: _reason,
                  hint: const Text('Todos los motivos'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los motivos'),
                    ),
                    for (final r in AdjustmentReason.values)
                      DropdownMenuItem(value: r, child: Text(r.label)),
                  ],
                  onChanged: (value) {
                    setState(() => _reason = value);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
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
      return const Center(child: Text('No hay ajustes'));
    }
    final hasMore = _items.length < _total;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: _items.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      key: const Key('adjustments-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final a = _items[index];
        return ListTile(
          key: Key('adjustment-row-${a.id}'),
          title: Text('${a.folio} · ${a.reason.label}'),
          subtitle: Text(
            '${a.warehouse.label} · ${a.itemCount} '
            '${a.itemCount == 1 ? 'partida' : 'partidas'} · '
            '${_dateFormat.format(a.createdAt.toLocal())}',
          ),
          trailing: DocumentStatusChip(
            label: a.status.label,
            highlight: a.status == AdjustmentStatus.draft,
          ),
          onTap: () => _open(a.id),
        );
      },
    );
  }
}
