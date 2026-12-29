import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/cash/presentation/close_session_dialog.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
final DateFormat _dayFormat = DateFormat('dd/MM/yyyy');

/// Sesiones y cortes (`/cash/sessions`): filtros de estado, caja y fechas,
/// "Cargar más"; en las abiertas de otros cajeros, "Cerrar" con motivo
/// (`cash.close_any`).
class CashSessionsPage extends ConsumerStatefulWidget {
  const CashSessionsPage({super.key});

  @override
  ConsumerState<CashSessionsPage> createState() => _CashSessionsPageState();
}

class _CashSessionsPageState extends ConsumerState<CashSessionsPage> {
  static const int _pageSize = 20;

  final List<CashSessionView> _items = [];
  CashSessionStatus? _status;
  String? _registerId;
  DateTimeRange? _range;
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
    final dates = range == null
        ? null
        : dayRangeToQuery(range.start, range.end);
    try {
      final result = await ref
          .read(cashApiProvider)
          .sessions(
            status: _status,
            cashRegisterId: _registerId,
            from: dates?.from,
            to: dates?.to,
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
      final message = SalesFailure.from(e).message;
      setState(() {
        _loading = false;
        _error = message;
      });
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
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    await _reload();
  }

  Future<void> _closeOther(CashSessionView session) async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await CloseSessionDialog.show(
      context,
      session: session,
      requireReason: true,
    );
    if (!mounted) return;
    if (outcome case OperationSucceeded()) {
      messenger.showSnackBar(const SnackBar(content: Text('Caja cerrada')));
    }
    if (outcome is! OperationCancelled) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final registers =
        ref.watch(activeCashRegistersProvider).value ??
        const <CashRegisterView>[];
    final range = _range;
    return Scaffold(
      appBar: AppBar(title: const Text('Cortes')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<CashSessionStatus?>(
                  key: const Key('sessions-status'),
                  value: _status,
                  hint: const Text('Todos los estados'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los estados'),
                    ),
                    for (final s in CashSessionStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (value) {
                    setState(() => _status = value);
                    _reload();
                  },
                ),
                DropdownButton<String?>(
                  key: const Key('sessions-register'),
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
                  onChanged: (value) {
                    setState(() => _registerId = value);
                    _reload();
                  },
                ),
                OutlinedButton.icon(
                  key: const Key('sessions-dates'),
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
                    onPressed: () {
                      setState(() => _range = null);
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
    final user = ref.watch(currentUserProvider);
    final canCloseAny = user?.can('cash.close_any') ?? false;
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
      return const Center(child: Text('No hay sesiones'));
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
                      key: const Key('sessions-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final s = _items[index];
        final difference = s.difference;
        final isOther = s.cashier.id != user?.id;
        return ListTile(
          key: Key('session-row-${s.id}'),
          title: Text('${s.cashRegister.name} · ${s.cashier.displayName}'),
          subtitle: Text(
            '${_dateFormat.format(s.openedAt.toLocal())} · '
            '${s.salesCount} ventas · ${formatMxn(s.salesTotal)}'
            '${difference == null ? '' : ' · ${differenceLabel(difference)}'}',
          ),
          trailing: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DocumentStatusChip(label: s.status.label, highlight: s.isOpen),
              if (s.isOpen && isOther && canCloseAny)
                TextButton(
                  key: Key('session-close-${s.id}'),
                  onPressed: () => _closeOther(s),
                  child: const Text('Cerrar'),
                ),
            ],
          ),
          onTap: () => context.push('/cash/sessions/${s.id}'),
        );
      },
    );
  }
}
