import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
// El modelo `KardexPage` (respuesta de la API) se llama igual que esta
// página: se importa con prefijo.
import 'package:cobros_front/features/inventory/domain/inventory_models.dart'
    hide KardexPage;
import 'package:cobros_front/features/inventory/domain/inventory_models.dart'
    as models
    show KardexPage;
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
final DateFormat _dayFormat = DateFormat('dd/MM/yyyy');

/// Kardex de una variante en un almacén
/// (`/inventory/kardex/:variantId/:warehouseId`), lo más reciente arriba, con
/// filtros de fechas y tipo y el mínimo (con `inventory.adjust`).
class KardexPage extends ConsumerStatefulWidget {
  const KardexPage({
    super.key,
    required this.variantId,
    required this.warehouseId,
  });

  final String variantId;
  final String warehouseId;

  @override
  ConsumerState<KardexPage> createState() => _KardexPageState();
}

class _KardexPageState extends ConsumerState<KardexPage> {
  static const int _pageSize = 20;

  final List<KardexEntry> _items = [];
  models.KardexPage? _header;
  DateTimeRange? _range;
  MovementType? _type;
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
    final range = _range;
    final query = range == null
        ? null
        : dayRangeToQuery(range.start, range.end);
    final type = _type;
    try {
      final result = await ref
          .read(inventoryApiProvider)
          .kardex(
            widget.variantId,
            widget.warehouseId,
            from: query?.from,
            to: query?.to,
            types: type == null ? const [] : [type],
            descending: true,
            page: _page + 1,
            pageSize: _pageSize,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        _header = result;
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

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _range,
    );
    if (range == null || !mounted) return;
    setState(() => _range = range);
    await _reload();
  }

  Future<void> _editMinimum(models.KardexPage header) async {
    final saved = await showDialog<StockEntry>(
      context: context,
      builder: (_) => MinimumDialog(
        variantId: widget.variantId,
        warehouseId: widget.warehouseId,
        unit: header.unit,
        current: header.balance.minimum,
      ),
    );
    if (saved != null && mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canAdjust = user?.can('inventory.adjust') ?? false;
    final showCosts = user?.can('inventory.read_costs') ?? false;
    final header = _header;

    return Scaffold(
      appBar: AppBar(title: const Text('Kardex')),
      body: header == null
          ? _buildEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KardexHeader(
                  header: header,
                  canAdjust: canAdjust,
                  showCosts: showCosts,
                  onMinimum: () => _editMinimum(header),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('kardex-dates'),
                        onPressed: _pickDates,
                        icon: const Icon(Icons.date_range_outlined),
                        label: Text(
                          _range == null
                              ? 'Todas las fechas'
                              : '${_dayFormat.format(_range!.start)} – '
                                    '${_dayFormat.format(_range!.end)}',
                        ),
                      ),
                      if (_range != null)
                        IconButton(
                          key: const Key('kardex-dates-clear'),
                          tooltip: 'Quitar fechas',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            setState(() => _range = null);
                            _reload();
                          },
                        ),
                      DropdownButton<MovementType?>(
                        key: const Key('kardex-type'),
                        value: _type,
                        hint: const Text('Todos los tipos'),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Todos los tipos'),
                          ),
                          for (final t in MovementType.values)
                            DropdownMenuItem(value: t, child: Text(t.label)),
                        ],
                        onChanged: (value) {
                          setState(() => _type = value);
                          _reload();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(child: _buildList(header.unit, showCosts)),
              ],
            ),
    );
  }

  Widget _buildEmpty() {
    if (_error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _reload, child: const Text('Reintentar')),
        ],
      ),
    );
  }

  Widget _buildList(StockUnit unit, bool showCosts) {
    final user = ref.watch(currentUserProvider);
    final canOpenSales = user?.can('sales.read') ?? false;
    final canOpenPurchases = user?.can('purchases.read') ?? false;
    if (_items.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return const Center(child: Text('Sin movimientos'));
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
                      key: const Key('kardex-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final entry = _items[index];
        return _KardexRow(
          key: Key('kardex-row-${entry.id}'),
          entry: entry,
          unit: unit,
          showCosts: showCosts,
          canOpenSales: canOpenSales,
          canOpenPurchases: canOpenPurchases,
        );
      },
    );
  }
}

class _KardexHeader extends StatelessWidget {
  const _KardexHeader({
    required this.header,
    required this.canAdjust,
    required this.showCosts,
    required this.onMinimum,
  });

  final models.KardexPage header;
  final bool canAdjust;
  final bool showCosts;
  final VoidCallback onMinimum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = header.unit;
    final balance = header.balance;
    final minimum = balance.minimum;
    final averageCost = balance.averageCost;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(header.product.name, style: theme.textTheme.titleLarge),
          Text('${header.variant.name} · ${header.variant.sku}'),
          Text('Almacén ${balance.warehouse.label}'),
          const SizedBox(height: 8),
          Text(
            'Existencia ${unit.format(balance.onHand)} · '
            'Disponible ${unit.format(balance.available)}',
            key: const Key('kardex-balance'),
            style: theme.textTheme.titleMedium,
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  minimum == null
                      ? 'Sin mínimo'
                      : 'Mínimo ${unit.format(minimum)}',
                  key: const Key('kardex-minimum-value'),
                  style: balance.belowMinimum
                      ? TextStyle(color: theme.colorScheme.error)
                      : null,
                ),
              ),
              if (canAdjust)
                TextButton.icon(
                  key: const Key('kardex-minimum'),
                  onPressed: onMinimum,
                  icon: const Icon(Icons.tune),
                  label: const Text('Mínimo'),
                ),
            ],
          ),
          if (showCosts)
            Text(
              'Costo promedio '
              '${averageCost == null ? 'sin costo' : formatUnitCost(averageCost)}',
            ),
          if (balance.hasCostPending)
            Text(
              'Costo pendiente: ${unit.format(balance.costPendingQuantity!)}',
              key: const Key('kardex-cost-pending'),
              style: TextStyle(color: theme.colorScheme.tertiary),
            ),
        ],
      ),
    );
  }
}

class _KardexRow extends StatelessWidget {
  const _KardexRow({
    super.key,
    required this.entry,
    required this.unit,
    required this.showCosts,
    required this.canOpenSales,
    required this.canOpenPurchases,
  });

  final KardexEntry entry;
  final StockUnit unit;
  final bool showCosts;

  /// `sales.read`: el folio de una venta abre su detalle.
  final bool canOpenSales;

  /// `purchases.read`: el folio de una recepción abre su orden de compra.
  final bool canOpenPurchases;

  @override
  Widget build(BuildContext context) {
    final document = entry.document;
    final inbound = entry.direction == StockDirection.inbound;
    final colors = Theme.of(context).colorScheme;
    final unitCost = entry.unitCost;
    final averageAfter = entry.averageCostAfter;
    final pending = entry.costPendingQuantity;
    final resolution = entry.costResolution;
    return ListTile(
      title: Row(
        children: [
          Flexible(child: Text(entry.type.label)),
          if (document != null) ...[
            const SizedBox(width: 8),
            if (_canOpen(document, canOpenSales, canOpenPurchases))
              Flexible(
                child: TextButton(
                  key: Key('kardex-document-${entry.id}'),
                  onPressed: () => context.push<Object?>(document.path),
                  child: Text(document.label),
                ),
              )
            else
              Flexible(child: Text(document.label)),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_dateFormat.format(entry.createdAt.toLocal())} · '
            '${entry.actor?.username ?? 'Sistema'}',
          ),
          if (showCosts)
            Text(
              'Costo ${unitCost == null ? '—' : formatUnitCost(unitCost)} · '
              'Promedio '
              '${averageAfter == null ? '—' : formatUnitCost(averageAfter)}',
            ),
          if (pending != null && pending > Decimal.zero)
            Text(
              'Costo pendiente: ${unit.format(pending)}',
              key: Key('kardex-cost-pending-${entry.id}'),
              style: TextStyle(color: colors.tertiary),
            ),
          if (showCosts && resolution != null && resolution.sources.isNotEmpty)
            Wrap(
              key: Key('kardex-cost-resolution-${entry.id}'),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  resolution.status == CostResolutionStatus.resolved
                      ? 'Costo resuelto '
                            '${formatUnitCost(resolution.unitCost!)} · de'
                      : 'Resuelto '
                            '${unit.format(resolution.resolvedQuantity)} · de',
                ),
                for (final link in resolution.sources)
                  _CostLinkButton(
                    owner: entry.id,
                    link: link,
                    canOpenSales: canOpenSales,
                    canOpenPurchases: canOpenPurchases,
                  ),
              ],
            ),
          if (showCosts)
            for (final link in entry.resolves)
              Wrap(
                key: Key('kardex-resolves-${entry.id}-${link.movementId}'),
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Costeó'),
                  _CostLinkButton(
                    owner: entry.id,
                    link: link,
                    canOpenSales: canOpenSales,
                    canOpenPurchases: canOpenPurchases,
                  ),
                  Text(
                    '(${unit.format(link.quantity)} a '
                    '${formatUnitCost(link.unitCost)})',
                  ),
                ],
              ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${inbound ? '+' : ''}${unit.format(entry.quantity)}',
            style: TextStyle(color: inbound ? colors.primary : colors.error),
          ),
          Text('Saldo ${unit.format(entry.onHandAfter)}'),
        ],
      ),
    );
  }
}

/// El folio de [document] abre su pantalla: la venta solo con `sales.read` y
/// la recepción de compra solo con `purchases.read`.
bool _canOpen(DocumentRef document, bool canOpenSales, bool canOpenPurchases) =>
    switch (document.type) {
      'sale' => canOpenSales,
      'purchase_receipt' =>
        canOpenPurchases && document.purchaseOrderId != null,
      _ => true,
    };

/// Folio del documento del otro lado de una resolución de costo; abre el
/// documento como el folio del renglón (la venta, solo con `sales.read`; la
/// recepción, solo con `purchases.read`).
class _CostLinkButton extends StatelessWidget {
  const _CostLinkButton({
    required this.owner,
    required this.link,
    required this.canOpenSales,
    required this.canOpenPurchases,
  });

  final String owner;
  final CostLink link;
  final bool canOpenSales;
  final bool canOpenPurchases;

  @override
  Widget build(BuildContext context) {
    final document = link.document;
    final label = document?.label ?? link.type.label;
    if (document == null ||
        !_canOpen(document, canOpenSales, canOpenPurchases)) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(label),
      );
    }
    return TextButton(
      key: Key('kardex-cost-link-$owner-${link.movementId}'),
      onPressed: () => context.push<Object?>(document.path),
      child: Text(label),
    );
  }
}

/// Mínimo de una variante en un almacén; vacío lo quita. Cierra con el
/// [StockEntry] guardado. El error de precisión de la API sale debajo del
/// campo.
class MinimumDialog extends ConsumerStatefulWidget {
  const MinimumDialog({
    super.key,
    required this.variantId,
    required this.warehouseId,
    required this.unit,
    this.current,
  });

  final String variantId;
  final String warehouseId;
  final StockUnit unit;
  final Decimal? current;

  @override
  ConsumerState<MinimumDialog> createState() => _MinimumDialogState();
}

class _MinimumDialogState extends ConsumerState<MinimumDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _value;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _value = TextEditingController(
      text: current == null
          ? ''
          : quantityToInput(current, widget.unit.precision),
    );
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final text = _value.text.trim();
    final precision = widget.unit.precision;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(inventoryApiProvider)
          .setMinimum(
            widget.variantId,
            widget.warehouseId,
            text.isEmpty
                ? null
                : parseQuantityInput(text, precision, allowZero: true),
            precision,
          );
      navigator.pop(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = InventoryFailure.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mínimo'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: QuantityField(
            key: const Key('minimum-quantity'),
            controller: _value,
            precision: widget.unit.precision,
            symbol: widget.unit.symbol,
            label: 'Cantidad mínima',
            helperText: 'Déjalo vacío para quitar el mínimo',
            allowZero: true,
            allowEmpty: true,
            errorText: _error,
            autofocus: true,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('minimum-save'),
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
