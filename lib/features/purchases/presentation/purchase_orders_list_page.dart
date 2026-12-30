import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';
import 'package:cobros_front/features/purchases/domain/due_date.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/domain/purchase_permissions.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/suppliers/presentation/widgets/supplier_picker_dialog.dart';

final DateFormat _dayFormat = DateFormat('dd/MM/yyyy');

/// Días del filtro "Por vencer".
const int dueSoonDays = 7;

/// Estados con una acción pendiente (se resaltan).
bool isOpenPurchaseStatus(PurchaseOrderStatus status) =>
    status == PurchaseOrderStatus.draft || status.isReceivable;

/// Órdenes de compra (`/purchases`): filtros de estado, proveedor (también
/// inactivos), almacén, fechas, recepciones directas y vencimiento; "Cargar
/// más"; "Nueva orden" ([canEditPurchaseDraft]) y "Recepción directa"
/// ([canReceiveDirect]).
class PurchaseOrdersListPage extends ConsumerStatefulWidget {
  const PurchaseOrdersListPage({super.key});

  @override
  ConsumerState<PurchaseOrdersListPage> createState() =>
      _PurchaseOrdersListPageState();
}

class _PurchaseOrdersListPageState
    extends ConsumerState<PurchaseOrdersListPage> {
  static const int _pageSize = 20;

  final List<PurchaseOrderSummary> _items = [];
  final Set<PurchaseOrderStatus> _statuses = {};
  ({String id, String name})? _supplier;
  String? _warehouseId;
  DateTimeRange? _range;
  bool _directOnly = false;
  DueStatus? _due;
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

  PurchaseOrderFilter _filter() {
    final range = _range;
    final dates = range == null
        ? null
        : dayRangeToQuery(range.start, range.end);
    return PurchaseOrderFilter(
      statuses: _statuses,
      supplierId: _supplier?.id,
      warehouseId: _warehouseId,
      from: dates?.from,
      to: dates?.to,
      origin: _directOnly ? PurchaseOrderOrigin.direct : null,
      dueStatus: _due,
      asOf: _due == null ? null : localDate(DateTime.now()),
      days: _due == DueStatus.dueSoon ? dueSoonDays : null,
    );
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
          .read(purchasesApiProvider)
          .list(_filter(), page: _page + 1, pageSize: _pageSize);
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
        _error = PurchaseFailure.from(e).message;
      });
    }
  }

  void _set(VoidCallback change) {
    setState(change);
    _reload();
  }

  Future<void> _pickSupplier() async {
    final s = await SupplierPickerDialog.show(context, includeInactive: true);
    if (s != null && mounted) {
      _set(() => _supplier = (id: s.id, name: s.displayName));
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked != null && mounted) _set(() => _range = picked);
  }

  Future<void> _open(String id) async {
    await context.push<Object?>('/purchases/$id');
    if (mounted) await _reload();
  }

  /// El alta y la directa vuelven con el id de la orden: se recarga y se
  /// abre su detalle.
  Future<void> _create(String path) async {
    final id = await context.push<String>(path);
    if (!mounted) return;
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final permissions =
        ref.watch(currentUserProvider)?.permissions ?? const <String>{};
    final range = _range;
    final supplier = _supplier;
    return Scaffold(
      appBar: AppBar(title: const Text('Compras')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (canEditPurchaseDraft(permissions))
                  FilledButton.icon(
                    key: const Key('purchases-new'),
                    onPressed: () => _create('/purchases/new'),
                    icon: const Icon(Icons.add),
                    label: const Text('Nueva orden'),
                  ),
                if (canReceiveDirect(permissions))
                  OutlinedButton.icon(
                    key: const Key('purchases-direct-new'),
                    onPressed: () => _create('/purchases/direct'),
                    icon: const Icon(Icons.move_to_inbox_outlined),
                    label: const Text('Recepción directa'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final s in PurchaseOrderStatus.values)
                  FilterChip(
                    key: Key('purchases-status-${s.apiValue}'),
                    label: Text(s.label),
                    selected: _statuses.contains(s),
                    onSelected: (selected) => _set(() {
                      if (selected) {
                        _statuses.add(s);
                      } else {
                        _statuses.remove(s);
                      }
                    }),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('purchases-supplier'),
                  onPressed: _pickSupplier,
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(supplier?.name ?? 'Todos los proveedores'),
                ),
                if (supplier != null)
                  IconButton(
                    key: const Key('purchases-supplier-clear'),
                    tooltip: 'Quitar filtro',
                    icon: const Icon(Icons.clear),
                    onPressed: () => _set(() => _supplier = null),
                  ),
                WarehouseDropdown(
                  key: const Key('purchases-warehouse'),
                  value: _warehouseId,
                  allLabel: 'Todos los almacenes',
                  onChanged: (value) => _set(() => _warehouseId = value),
                ),
                OutlinedButton.icon(
                  key: const Key('purchases-dates'),
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(
                    range == null
                        ? 'Todas las fechas'
                        : '${_dayFormat.format(range.start)} – '
                              '${_dayFormat.format(range.end)}',
                  ),
                ),
                if (range != null)
                  IconButton(
                    tooltip: 'Quitar fechas',
                    icon: const Icon(Icons.clear),
                    onPressed: () => _set(() => _range = null),
                  ),
                FilterChip(
                  key: const Key('purchases-direct'),
                  label: const Text('Recepciones directas'),
                  selected: _directOnly,
                  onSelected: (value) => _set(() => _directOnly = value),
                ),
                for (final d in DueStatus.values)
                  ChoiceChip(
                    key: Key('purchases-due-${d.apiValue}'),
                    label: Text(d.label),
                    selected: _due == d,
                    onSelected: (selected) =>
                        _set(() => _due = selected ? d : null),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildList(permissions)),
        ],
      ),
    );
  }

  Widget _buildList(Set<String> permissions) {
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
      return const Center(child: Text('No hay órdenes de compra'));
    }
    final showCosts = permissions.contains('inventory.read_costs');
    final today = localDate(DateTime.now());
    final colors = Theme.of(context).colorScheme;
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
                      key: const Key('purchases-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final o = _items[index];
        final total = o.total;
        final due = o.earliestDueDate;
        final overdue = due != null && due.compareTo(today) < 0;
        return ListTile(
          key: Key('purchase-row-${o.id}'),
          title: Text('${o.folio} · ${o.supplier.displayName}'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  o.warehouse.label,
                  '${o.itemCount} ${o.itemCount == 1 ? 'partida' : 'partidas'}',
                  formatPurchaseDate(o.createdAt),
                  if (o.origin == PurchaseOrderOrigin.direct) o.origin.label,
                  if (showCosts && total != null) formatMxn(total),
                  if (due != null) 'Vence ${formatDayText(due)}',
                ].join(' · '),
              ),
              if (overdue)
                Text(
                  'Vencida',
                  key: Key('purchase-row-${o.id}-overdue'),
                  style: TextStyle(color: colors.error),
                ),
            ],
          ),
          trailing: DocumentStatusChip(
            label: o.status.label,
            highlight: isOpenPurchaseStatus(o.status),
          ),
          onTap: () => _open(o.id),
        );
      },
    );
  }
}
