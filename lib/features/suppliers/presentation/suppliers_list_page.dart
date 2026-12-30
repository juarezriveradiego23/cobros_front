import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_failure.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_providers.dart';
import 'package:cobros_front/features/suppliers/presentation/widgets/supplier_picker_dialog.dart';

/// Proveedores (`/suppliers`): búsqueda (Enter recarga), filtro
/// Activos/Inactivos/Todos, "Cargar más" y "Nuevo proveedor" (con
/// `suppliers.manage`).
class SuppliersListPage extends ConsumerStatefulWidget {
  const SuppliersListPage({super.key});

  @override
  ConsumerState<SuppliersListPage> createState() => _SuppliersListPageState();
}

class _SuppliersListPageState extends ConsumerState<SuppliersListPage> {
  static const int _pageSize = 20;

  final _search = TextEditingController();
  final List<SupplierSummary> _items = [];
  CatalogStatus _status = CatalogStatus.active;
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
          .read(suppliersApiProvider)
          .list(
            search: search.length > supplierSearchMax
                ? search.substring(0, supplierSearchMax)
                : search,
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
      final message = SupplierFailure.from(e).message;
      setState(() {
        _loading = false;
        _error = message;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _open(String id) async {
    await context.push<Object?>('/suppliers/$id');
    if (mounted) await _reload();
  }

  /// El alta vuelve con el id del proveedor nuevo: se recarga y se abre.
  Future<void> _create() async {
    final id = await context.push<String>('/suppliers/new');
    if (!mounted) return;
    await _reload();
    if (id != null && mounted) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canManage = user?.can('suppliers.manage') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Proveedores')),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('suppliers-new'),
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo proveedor'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              key: const Key('suppliers-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Buscar',
                hintText: 'Razón social, nombre comercial o RFC',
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<CatalogStatus>(
                key: const Key('suppliers-status'),
                segments: const [
                  ButtonSegment(
                    value: CatalogStatus.active,
                    label: Text('Activos'),
                  ),
                  ButtonSegment(
                    value: CatalogStatus.inactive,
                    label: Text('Inactivos'),
                  ),
                  ButtonSegment(value: CatalogStatus.all, label: Text('Todos')),
                ],
                selected: {_status},
                onSelectionChanged: (selection) {
                  setState(() => _status = selection.first);
                  _reload();
                },
              ),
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
      return const Center(child: Text('No hay proveedores'));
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
                      key: const Key('suppliers-load-more'),
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
          );
        }
        final s = _items[index];
        return ListTile(
          key: Key('supplier-row-${s.id}'),
          title: Text(s.displayName),
          subtitle: Text(
            [
              supplierSubtitle(s),
              if (s.phone != null) 'Tel. ${s.phone}',
            ].join(' · '),
          ),
          trailing: s.isActive
              ? null
              : const Chip(
                  label: Text('Inactivo'),
                  visualDensity: VisualDensity.compact,
                ),
          onTap: () => _open(s.id),
        );
      },
    );
  }
}
