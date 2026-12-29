import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/presentation/scanner_support.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

/// Existencias (`/inventory/stock`) con búsqueda (Enter recarga: sirve para
/// lectores USB), cámara donde hay soporte, filtros y "Cargar más". Tocar una
/// fila abre su kardex.
class StockListPage extends ConsumerStatefulWidget {
  const StockListPage({super.key});

  @override
  ConsumerState<StockListPage> createState() => _StockListPageState();
}

class _StockListPageState extends ConsumerState<StockListPage> {
  static const int _pageSize = 20;

  final _search = TextEditingController();
  final List<StockRow> _items = [];
  String? _warehouseId;
  bool _belowMinimum = false;
  bool _nonZero = false;
  bool _negative = false;
  bool _costPending = false;
  int _page = 0;
  int _total = 0;
  bool _loading = false;
  String? _error;

  /// Sube en cada [_reload]: la respuesta de una consulta anterior se
  /// descarta.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
    final search = _search.text.trim();
    try {
      final result = await ref
          .read(inventoryApiProvider)
          .stock(
            warehouseId: _warehouseId,
            search: search.length > searchMax
                ? search.substring(0, searchMax)
                : search,
            belowMinimum: _belowMinimum,
            nonZero: _nonZero,
            negative: _negative,
            costPending: _costPending,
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

  Future<void> _open(StockRow row) async {
    await context.push<Object?>(
      '/inventory/kardex/${row.variant.id}/${row.warehouse.id}',
    );
    if (mounted) await _reload();
  }

  Future<void> _scan() async {
    final code = await context.push<String>('/scan');
    if (code == null || !mounted) return;
    _search.text = code;
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final showCosts = user?.can('inventory.read_costs') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Existencias')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('stock-search'),
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Buscar',
                      hintText: 'Nombre, SKU o código de barras',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Buscar',
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _reload,
                      ),
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                ),
                if (cameraScanSupported()) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    key: const Key('stock-scan'),
                    tooltip: 'Escanear código',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _scan,
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                WarehouseDropdown(
                  key: const Key('stock-warehouse'),
                  value: _warehouseId,
                  allLabel: 'Todos los almacenes',
                  onChanged: (value) {
                    setState(() => _warehouseId = value);
                    _reload();
                  },
                ),
                FilterChip(
                  key: const Key('stock-below-minimum'),
                  label: const Text('Bajo mínimo'),
                  selected: _belowMinimum,
                  onSelected: (value) {
                    setState(() => _belowMinimum = value);
                    _reload();
                  },
                ),
                FilterChip(
                  key: const Key('stock-non-zero'),
                  label: const Text('Con existencia'),
                  selected: _nonZero,
                  onSelected: (value) {
                    setState(() => _nonZero = value);
                    _reload();
                  },
                ),
                FilterChip(
                  key: const Key('stock-negative'),
                  label: const Text('Existencia negativa'),
                  selected: _negative,
                  onSelected: (value) {
                    setState(() => _negative = value);
                    _reload();
                  },
                ),
                FilterChip(
                  key: const Key('stock-cost-pending'),
                  label: const Text('Costo pendiente'),
                  tooltip: 'Ventas sin costo que ninguna entrada ha costeado',
                  selected: _costPending,
                  onSelected: (value) {
                    setState(() => _costPending = value);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildList(showCosts)),
        ],
      ),
    );
  }

  Widget _buildList(bool showCosts) {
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
      return const Center(child: Text('No hay existencias'));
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
                      key: const Key('stock-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final row = _items[index];
        return StockRowTile(
          key: Key('stock-row-${row.inventoryId}'),
          row: row,
          showCosts: showCosts,
          onTap: () => _open(row),
        );
      },
    );
  }
}

/// Fila de existencias: producto, variante, SKU, almacén, existencia,
/// reservado, disponible, mínimo y, con permiso, promedio y valor.
class StockRowTile extends StatelessWidget {
  const StockRowTile({
    super.key,
    required this.row,
    required this.showCosts,
    this.onTap,
  });

  final StockRow row;
  final bool showCosts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final unit = row.unit;
    final colors = Theme.of(context).colorScheme;
    final minimum = row.minimum;
    final averageCost = row.averageCost;
    return ListTile(
      onTap: onTap,
      isThreeLine: true,
      title: Text('${row.product.name} · ${row.variant.name}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${row.variant.sku} · ${row.warehouse.label}'),
          Text(
            'Existencia ${unit.format(row.onHand)} · '
            'Reservado ${unit.format(row.reserved)} · '
            'Disponible ${unit.format(row.available)}',
            key: Key('stock-quantities-${row.inventoryId}'),
            style: row.isNegative ? TextStyle(color: colors.error) : null,
          ),
          if (row.isNegative)
            Text(
              'Negativa',
              key: Key('stock-negative-${row.inventoryId}'),
              style: TextStyle(
                color: colors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (row.hasCostPending)
            Text(
              'Costo pendiente: ${unit.format(row.costPendingQuantity!)}',
              key: Key('stock-cost-pending-${row.inventoryId}'),
              style: TextStyle(color: colors.tertiary),
            ),
          Text(
            minimum == null
                ? 'Sin mínimo'
                : 'Mínimo ${unit.format(minimum)}'
                      '${row.belowMinimum ? ' · Bajo mínimo' : ''}',
            style: row.belowMinimum ? TextStyle(color: colors.error) : null,
          ),
          if (showCosts)
            Text(
              'Promedio '
              '${averageCost == null ? 'sin costo' : formatUnitCost(averageCost)}'
              ' · Valor ${formatMxn(row.stockValue ?? Decimal.zero)}',
              key: Key('stock-costs-${row.inventoryId}'),
            ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}
