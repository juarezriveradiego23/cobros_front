import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
final DateFormat _dayFormat = DateFormat('dd/MM/yyyy');

/// Ventas (`/sales`): filtros de fechas, caja, estado, forma de pago, folio,
/// "Con pago rechazado" y "Con transferencia pendiente", y "Cargar más". Con
/// [cashSessionId] (`?cashSessionId=`) solo las de esa sesión.
class SalesListPage extends ConsumerStatefulWidget {
  const SalesListPage({super.key, this.cashSessionId});

  final String? cashSessionId;

  @override
  ConsumerState<SalesListPage> createState() => _SalesListPageState();
}

class _SalesListPageState extends ConsumerState<SalesListPage> {
  static const int _pageSize = 20;

  final _folio = TextEditingController();
  final List<SaleSummary> _items = [];
  late String? _sessionId = widget.cashSessionId;
  DateTimeRange? _range;
  String? _registerId;
  SaleStatus? _status;
  PaymentMethod? _method;
  bool _rejected = false;
  bool _pendingTransfer = false;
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

  @override
  void dispose() {
    _folio.dispose();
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
    final range = _range;
    final dates = range == null
        ? null
        : dayRangeToQuery(range.start, range.end);
    try {
      final result = await ref
          .read(salesApiProvider)
          .list(
            from: dates?.from,
            to: dates?.to,
            cashRegisterId: _registerId,
            cashSessionId: _sessionId,
            status: _status,
            paymentMethod: _method,
            hasRejectedPayment: _rejected ? true : null,
            hasPendingTransfer: _pendingTransfer ? true : null,
            folio: _folio.text,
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
      setState(() {
        _loading = false;
        _error = SalesFailure.from(e).message;
      });
    }
  }

  void _set(VoidCallback change) {
    setState(change);
    _reload();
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
    await context.push<Object?>('/sales/$id');
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final registers =
        ref.watch(activeCashRegistersProvider).value ??
        const <CashRegisterView>[];
    final range = _range;
    return Scaffold(
      appBar: AppBar(title: const Text('Ventas')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 200,
                  child: TextField(
                    key: const Key('sales-folio'),
                    controller: _folio,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      labelText: 'Folio',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _reload(),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('sales-dates'),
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
                DropdownButton<String?>(
                  key: const Key('sales-register'),
                  value: registers.any((r) => r.id == _registerId)
                      ? _registerId
                      : null,
                  hint: const Text('Todas las cajas'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las cajas'),
                    ),
                    for (final r in registers)
                      DropdownMenuItem(value: r.id, child: Text(r.name)),
                  ],
                  onChanged: (value) => _set(() => _registerId = value),
                ),
                DropdownButton<SaleStatus?>(
                  key: const Key('sales-status'),
                  value: _status,
                  hint: const Text('Todos los estados'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los estados'),
                    ),
                    for (final s in SaleStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (value) => _set(() => _status = value),
                ),
                DropdownButton<PaymentMethod?>(
                  key: const Key('sales-method'),
                  value: _method,
                  hint: const Text('Todas las formas de pago'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las formas de pago'),
                    ),
                    for (final m in PaymentMethod.values)
                      DropdownMenuItem(value: m, child: Text(m.label)),
                  ],
                  onChanged: (value) => _set(() => _method = value),
                ),
                FilterChip(
                  key: const Key('sales-rejected'),
                  label: const Text('Con pago rechazado'),
                  selected: _rejected,
                  onSelected: (value) => _set(() => _rejected = value),
                ),
                FilterChip(
                  key: const Key('sales-pending-transfer'),
                  label: const Text('Con transferencia pendiente'),
                  selected: _pendingTransfer,
                  onSelected: (value) => _set(() => _pendingTransfer = value),
                ),
                if (_sessionId != null)
                  InputChip(
                    key: const Key('sales-session'),
                    label: const Text('Solo una sesión de caja'),
                    onDeleted: () => _set(() => _sessionId = null),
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
      return const Center(child: Text('No hay ventas'));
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
                      key: const Key('sales-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final s = _items[index];
        final flags = [
          if (s.flags.hasRejectedPayment) 'Pago rechazado',
          if (s.flags.hasPendingTransfer) 'Transferencia pendiente',
          if (s.flags.hasPendingRefund) 'Reembolso pendiente',
        ];
        return ListTile(
          key: Key('sale-row-${s.id}'),
          title: Text('${s.folio} · ${formatMxn(s.total)}'),
          subtitle: Text(
            '${_dateFormat.format(s.createdAt.toLocal())} · '
            '${s.cashRegisterName} · ${s.cashier.username} · '
            '${s.paymentMethods.map((m) => m.label).join(', ')}'
            '${flags.isEmpty ? '' : ' · ${flags.join(' · ')}'}',
          ),
          trailing: DocumentStatusChip(
            label: s.status.label,
            highlight: s.status == SaleStatus.completed,
          ),
          onTap: () => _open(s.id),
        );
      },
    );
  }
}
