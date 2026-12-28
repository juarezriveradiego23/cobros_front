import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/presentation/scanner_support.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

/// Busca una variante con su existencia en [warehouseId] (nombre, SKU o
/// código; Enter busca, así que sirve el lector USB; cámara donde hay
/// soporte). Si un código escaneado deja un solo resultado, se elige solo.
/// Cierra con la [VariantOption] elegida.
class VariantPickerDialog extends ConsumerStatefulWidget {
  const VariantPickerDialog({
    super.key,
    required this.warehouseId,
    this.excludeVariantIds = const {},
  });

  final String warehouseId;

  /// Variantes que ya están en el documento.
  final Set<String> excludeVariantIds;

  static Future<VariantOption?> show(
    BuildContext context, {
    required String warehouseId,
    Set<String> excludeVariantIds = const {},
  }) => showDialog<VariantOption>(
    context: context,
    builder: (_) => VariantPickerDialog(
      warehouseId: warehouseId,
      excludeVariantIds: excludeVariantIds,
    ),
  );

  @override
  ConsumerState<VariantPickerDialog> createState() =>
      _VariantPickerDialogState();
}

class _VariantPickerDialogState extends ConsumerState<VariantPickerDialog> {
  final _search = TextEditingController();
  List<VariantOption> _items = const [];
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

  /// Con [autoPick] (código escaneado o leído), un único resultado se elige.
  Future<void> _load({bool autoPick = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final search = _search.text.trim();
    try {
      final page = await ref
          .read(inventoryApiProvider)
          .variantOptions(
            widget.warehouseId,
            search: search.length > searchMax
                ? search.substring(0, searchMax)
                : search,
          );
      if (!mounted || generation != _generation) return;
      final items = [
        for (final o in page.items)
          if (!widget.excludeVariantIds.contains(o.variant.id)) o,
      ];
      if (autoPick && items.length == 1) {
        navigator.pop(items.single);
        return;
      }
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = InventoryFailure.from(e).message;
      });
    }
  }

  Future<void> _scan() async {
    final code = await context.push<String>('/scan');
    if (code == null || !mounted) return;
    _search.text = code;
    await _load(autoPick: true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar partida'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('picker-search'),
                    controller: _search,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      labelText: 'Buscar',
                      hintText: 'Nombre, SKU o código de barras',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _load(autoPick: true),
                  ),
                ),
                if (cameraScanSupported())
                  IconButton(
                    key: const Key('picker-scan'),
                    tooltip: 'Escanear código',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _scan,
                  ),
              ],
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
        final o = _items[index];
        return ListTile(
          key: Key('picker-option-${o.variant.id}'),
          title: Text('${o.product.name} · ${o.variant.name}'),
          subtitle: Text(
            '${o.variant.sku} · Existencia ${o.unit.format(o.onHand)} · '
            'Disponible ${o.unit.format(o.available)}',
          ),
          onTap: () => Navigator.of(context).pop(o),
        );
      },
    );
  }
}
