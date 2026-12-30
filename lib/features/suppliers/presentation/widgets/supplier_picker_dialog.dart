import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_failure.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_providers.dart';

/// Busca un proveedor (razón social, nombre comercial o RFC; Enter busca).
/// Por defecto solo los activos (`status=active`: formulario de la orden y
/// recepción directa); con [includeInactive] pide `status=all` y marca los
/// inactivos con "Inactivo" (filtro de la lista de órdenes). Cierra con el
/// [SupplierSummary] elegido.
class SupplierPickerDialog extends ConsumerStatefulWidget {
  const SupplierPickerDialog({super.key, this.includeInactive = false});

  final bool includeInactive;

  static Future<SupplierSummary?> show(
    BuildContext context, {
    bool includeInactive = false,
  }) => showDialog<SupplierSummary>(
    context: context,
    builder: (_) => SupplierPickerDialog(includeInactive: includeInactive),
  );

  @override
  ConsumerState<SupplierPickerDialog> createState() =>
      _SupplierPickerDialogState();
}

class _SupplierPickerDialogState extends ConsumerState<SupplierPickerDialog> {
  final _search = TextEditingController();
  List<SupplierSummary> _items = const [];
  bool _loading = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    final search = _search.text.trim();
    try {
      final page = await ref
          .read(suppliersApiProvider)
          .list(
            search: search.length > supplierSearchMax
                ? search.substring(0, supplierSearchMax)
                : search,
            status: widget.includeInactive
                ? CatalogStatus.all
                : CatalogStatus.active,
            pageSize: 50,
          );
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = SupplierFailure.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Elegir proveedor'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('supplier-picker-search'),
              controller: _search,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                labelText: 'Buscar',
                hintText: 'Razón social, nombre comercial o RFC',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) => _load(),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildList()),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!));
    if (_items.isEmpty) return const Center(child: Text('Sin resultados'));
    return ListView.builder(
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final s = _items[index];
        return ListTile(
          key: Key('supplier-option-${s.id}'),
          title: Text(s.displayName),
          subtitle: Text(supplierSubtitle(s)),
          trailing: widget.includeInactive && !s.isActive
              ? const Chip(
                  label: Text('Inactivo'),
                  visualDensity: VisualDensity.compact,
                )
              : null,
          onTap: () => Navigator.of(context).pop(s),
        );
      },
    );
  }
}

/// Razón social (si hay nombre comercial), RFC y días de crédito.
String supplierSubtitle(SupplierSummary s) => [
  if (s.tradeName != null) s.legalName,
  s.rfc ?? 'Sin RFC',
  creditDaysText(s.creditDays),
].join(' · ');

/// `Contado` o `Crédito 30 días`.
String creditDaysText(int days) =>
    days == 0 ? 'Contado' : 'Crédito $days ${days == 1 ? 'día' : 'días'}';
