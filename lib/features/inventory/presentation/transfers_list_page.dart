import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Transferencias (`/inventory/transfers`) con filtros de estado, origen y
/// destino, "Cargar más" y "Nueva transferencia" (con `inventory.transfer`).
class TransfersListPage extends ConsumerStatefulWidget {
  const TransfersListPage({super.key});

  @override
  ConsumerState<TransfersListPage> createState() => _TransfersListPageState();
}

class _TransfersListPageState extends ConsumerState<TransfersListPage> {
  static const int _pageSize = 20;

  final List<TransferSummary> _items = [];
  TransferStatus? _status;
  String? _sourceId;
  String? _destinationId;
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
          .read(transfersApiProvider)
          .list(
            sourceWarehouseId: _sourceId,
            destinationWarehouseId: _destinationId,
            status: _status,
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
    await context.push<Object?>('/inventory/transfers/$id');
    if (mounted) await _reload();
  }

  Future<void> _create() async {
    final id = await context.push<String>('/inventory/transfers/new');
    if (!mounted) return;
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canTransfer = user?.can('inventory.transfer') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Transferencias')),
      floatingActionButton: canTransfer
          ? FloatingActionButton.extended(
              key: const Key('transfers-new'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Nueva transferencia'),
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
                DropdownButton<TransferStatus?>(
                  key: const Key('transfers-status'),
                  value: _status,
                  hint: const Text('Todos los estados'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los estados'),
                    ),
                    for (final s in TransferStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (value) {
                    setState(() => _status = value);
                    _reload();
                  },
                ),
                WarehouseDropdown(
                  key: const Key('transfers-source'),
                  value: _sourceId,
                  allLabel: 'Todos los orígenes',
                  onChanged: (value) {
                    setState(() => _sourceId = value);
                    _reload();
                  },
                ),
                WarehouseDropdown(
                  key: const Key('transfers-destination'),
                  value: _destinationId,
                  allLabel: 'Todos los destinos',
                  onChanged: (value) {
                    setState(() => _destinationId = value);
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
      return const Center(child: Text('No hay transferencias'));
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
                      key: const Key('transfers-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final t = _items[index];
        return ListTile(
          key: Key('transfer-row-${t.id}'),
          title: Text(t.folio),
          subtitle: Text(
            '${t.source.label} → ${t.destination.label} · ${t.itemCount} '
            '${t.itemCount == 1 ? 'partida' : 'partidas'} · '
            '${_dateFormat.format(t.createdAt.toLocal())}',
          ),
          trailing: DocumentStatusChip(
            label: t.status.label,
            highlight:
                t.status == TransferStatus.draft ||
                t.status == TransferStatus.sent,
          ),
          onTap: () => _open(t.id),
        );
      },
    );
  }
}
