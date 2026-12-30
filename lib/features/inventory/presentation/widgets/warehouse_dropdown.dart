import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';

/// Almacenes activos. Con [allLabel] es un filtro (`null` = todos); sin él es
/// un campo de formulario obligatorio con [label]. [excludeId] quita un
/// almacén de las opciones (el origen de una transferencia). Con [branchId]
/// solo ofrece los almacenes de esa sucursal (editar una orden de compra);
/// un [value] fuera del filtro se trata como ausente.
class WarehouseDropdown extends ConsumerWidget {
  const WarehouseDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.allLabel,
    this.label = 'Almacén',
    this.excludeId,
    this.enabled = true,
    this.branchId,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final String? allLabel;
  final String label;
  final String? excludeId;
  final bool enabled;
  final String? branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warehouses = [
      for (final w in ref.watch(activeWarehousesProvider).value ?? const [])
        if (w.id != excludeId && (branchId == null || w.branch.id == branchId))
          w,
    ];
    final selected = warehouses.any((w) => w.id == value) ? value : null;
    final items = [
      for (final w in warehouses)
        DropdownMenuItem<String?>(value: w.id, child: Text(w.label)),
    ];
    final all = allLabel;
    if (all != null) {
      return DropdownButton<String?>(
        value: selected,
        hint: Text(all),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(all)),
          ...items,
        ],
        onChanged: enabled ? onChanged : null,
      );
    }
    return DropdownButtonFormField<String?>(
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      validator: (v) => v == null ? 'Elige un almacén' : null,
      onChanged: enabled ? onChanged : null,
    );
  }
}
