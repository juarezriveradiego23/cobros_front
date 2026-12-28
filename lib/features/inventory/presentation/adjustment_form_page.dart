import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/inventory/domain/adjustment_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/variant_picker_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

/// Partida en captura.
class _DraftLine {
  _DraftLine({
    required this.variantId,
    required this.title,
    required this.sku,
    required this.unit,
    this.currentOnHand,
    String quantity = '',
    String counted = '',
    this.direction,
    String cost = '',
  }) : quantity = TextEditingController(text: quantity),
       counted = TextEditingController(text: counted),
       cost = TextEditingController(text: cost);

  final String variantId;
  final String title;
  final String sku;
  final StockUnit unit;

  /// Existencia en el almacén del ajuste (referencia del conteo).
  Decimal? currentOnHand;
  final TextEditingController quantity;
  final TextEditingController counted;
  final TextEditingController cost;
  StockDirection? direction;

  /// Error de la API para esta partida (`line`).
  String? error;

  void dispose() {
    quantity.dispose();
    counted.dispose();
    cost.dispose();
  }
}

/// Alta (`/inventory/adjustments/new`) y edición de un borrador
/// (`/inventory/adjustments/:id/edit`). El alta cierra con el id del
/// borrador; la edición, con `true`.
class AdjustmentFormPage extends ConsumerStatefulWidget {
  const AdjustmentFormPage({super.key, this.adjustmentId});

  final String? adjustmentId;

  @override
  ConsumerState<AdjustmentFormPage> createState() => _AdjustmentFormPageState();
}

class _AdjustmentFormPageState extends ConsumerState<AdjustmentFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _notes = TextEditingController();
  final List<_DraftLine> _lines = [];
  String? _warehouseId;
  AdjustmentReason? _reason;
  bool _loading = false;
  String? _loadError;
  bool _saving = false;

  bool get _editing => widget.adjustmentId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final a = await ref
          .read(adjustmentsApiProvider)
          .get(widget.adjustmentId!);
      if (!mounted) return;
      if (a.status != AdjustmentStatus.draft) {
        setState(() {
          _loading = false;
          _loadError = 'Solo se puede editar un ajuste en borrador.';
        });
        return;
      }
      setState(() {
        _loading = false;
        _warehouseId = a.warehouse.id;
        _reason = a.reason;
        _notes.text = a.notes ?? '';
        for (final item in a.items) {
          final precision = item.unit.precision;
          final quantity = item.quantity;
          final counted = item.countedQuantity;
          _lines.add(
            _DraftLine(
              variantId: item.variant.id,
              title: '${item.product.name} · ${item.variant.name}',
              sku: item.variant.sku,
              unit: item.unit,
              currentOnHand: item.currentOnHand,
              quantity: quantity == null
                  ? ''
                  : quantityToInput(quantity, precision),
              counted: counted == null
                  ? ''
                  : quantityToInput(counted, precision),
              direction: a.reason.usesDirection ? item.direction : null,
              cost: item.unitCost == null ? '' : costToJson(item.unitCost!),
            ),
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = AuthFailure.from(e).message;
      });
    }
  }

  void _changeWarehouse(String? id) {
    if (id == _warehouseId) return;
    setState(() {
      _warehouseId = id;
      // La existencia de referencia era del almacén anterior.
      for (final line in _lines) {
        line.currentOnHand = null;
      }
    });
  }

  Future<void> _changeReason(AdjustmentReason? reason) async {
    if (reason == null || reason == _reason) return;
    if (_lines.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cambiar el motivo'),
          content: Text(
            'Se vaciarán los campos de las partidas que el motivo '
            '"${reason.label}" no admite.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('reason-change-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cambiar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _reason = reason;
      for (final line in _lines) {
        if (!reason.usesQuantity) line.quantity.clear();
        if (!reason.usesCountedQuantity) line.counted.clear();
        if (!reason.usesDirection) line.direction = null;
        if (reason.costRule(line.direction) == CostRule.forbidden) {
          line.cost.clear();
        }
        line.error = null;
      }
    });
  }

  Future<void> _addLine() async {
    final warehouseId = _warehouseId;
    if (warehouseId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Elige primero el almacén')));
      return;
    }
    final option = await VariantPickerDialog.show(
      context,
      warehouseId: warehouseId,
      excludeVariantIds: {for (final l in _lines) l.variantId},
    );
    if (option == null || !mounted) return;
    setState(() {
      _lines.add(
        _DraftLine(
          variantId: option.variant.id,
          title: '${option.product.name} · ${option.variant.name}',
          sku: option.variant.sku,
          unit: option.unit,
          currentOnHand: option.onHand,
        ),
      );
    });
  }

  void _removeLine(int index) {
    final line = _lines[index];
    setState(() => _lines.removeAt(index));
    // Los campos de la partida se desmontan en el siguiente cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
  }

  Future<void> _save(bool canReadCosts) async {
    final messenger = ScaffoldMessenger.of(context);
    final reason = _reason;
    final warehouseId = _warehouseId;
    final valid = _formKey.currentState!.validate();
    String? problem;
    if (reason == null) {
      problem = 'Elige un motivo';
    } else if (_lines.isEmpty) {
      problem = 'Agrega al menos una partida';
    } else if (reason.usesDirection && _lines.any((l) => l.direction == null)) {
      problem = 'Elige entrada o salida en cada partida';
    }
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    if (!valid || warehouseId == null || reason == null) return;

    final draft = AdjustmentDraft(
      warehouseId: warehouseId,
      reason: reason,
      notes: _notes.text,
      items: [
        for (final l in _lines)
          AdjustmentDraftItem(
            variantId: l.variantId,
            precision: l.unit.precision,
            quantity: reason.usesQuantity
                ? parseQuantityInput(l.quantity.text, l.unit.precision)
                : null,
            direction: reason.usesDirection ? l.direction : null,
            countedQuantity: reason.usesCountedQuantity
                ? parseQuantityInput(
                    l.counted.text,
                    l.unit.precision,
                    allowZero: true,
                  )
                : null,
            unitCost:
                canReadCosts &&
                    reason.costRule(l.direction) != CostRule.forbidden &&
                    l.cost.text.trim().isNotEmpty
                ? parseCostInput(l.cost.text)
                : null,
          ),
      ],
    );
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      for (final line in _lines) {
        line.error = null;
      }
    });
    try {
      final api = ref.read(adjustmentsApiProvider);
      if (_editing) {
        await api.update(widget.adjustmentId!, draft);
        messenger.showSnackBar(
          const SnackBar(content: Text('Ajuste guardado')),
        );
        navigator.pop(true);
      } else {
        final saved = await api.create(draft);
        messenger.showSnackBar(
          SnackBar(content: Text('Ajuste ${saved.folio} creado')),
        );
        navigator.pop(saved.id);
      }
    } catch (e) {
      final failure = InventoryFailure.from(e);
      if (!mounted) return;
      final line = failure.line;
      setState(() {
        _saving = false;
        if (line != null && line >= 1 && line <= _lines.length) {
          _lines[line - 1].error = failure.message;
        }
      });
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canReadCosts = user?.can('inventory.read_costs') ?? false;
    final reason = _reason;

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Editar ajuste' : 'Nuevo ajuste')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(child: Text(_loadError!, textAlign: TextAlign.center))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  WarehouseDropdown(
                    key: const Key('adjustment-warehouse'),
                    value: _warehouseId,
                    onChanged: _changeWarehouse,
                  ),
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(labelText: 'Motivo'),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<AdjustmentReason>(
                        key: const Key('adjustment-reason'),
                        value: reason,
                        isDense: true,
                        isExpanded: true,
                        hint: const Text('Elige un motivo'),
                        items: [
                          for (final r in AdjustmentReason.values)
                            DropdownMenuItem(value: r, child: Text(r.label)),
                        ],
                        onChanged: _changeReason,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('adjustment-notes'),
                    controller: _notes,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notas (opcional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Partidas',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('adjustment-add-line'),
                        onPressed: _saving || _lines.length >= 200
                            ? null
                            : _addLine,
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar partida'),
                      ),
                    ],
                  ),
                  if (_lines.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Sin partidas'),
                    ),
                  for (final (index, line) in _lines.indexed)
                    _LineEditor(
                      key: ObjectKey(line),
                      index: index,
                      line: line,
                      reason: reason,
                      canReadCosts: canReadCosts,
                      onRemove: _saving ? null : () => _removeLine(index),
                      onDirection: (d) => setState(() {
                        line.direction = d;
                        if (reason?.costRule(d) == CostRule.forbidden) {
                          line.cost.clear();
                        }
                      }),
                    ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const Key('adjustment-save'),
                      onPressed: _saving ? null : () => _save(canReadCosts),
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Editor de una partida según el motivo: cantidad; cantidad y dirección
/// (corrección); cantidad contada con la existencia de referencia (conteo);
/// costo cuando el motivo lo pide o lo permite y hay `inventory.read_costs`.
class _LineEditor extends StatelessWidget {
  const _LineEditor({
    super.key,
    required this.index,
    required this.line,
    required this.reason,
    required this.canReadCosts,
    required this.onRemove,
    required this.onDirection,
  });

  final int index;
  final _DraftLine line;
  final AdjustmentReason? reason;
  final bool canReadCosts;
  final VoidCallback? onRemove;
  final ValueChanged<StockDirection?> onDirection;

  @override
  Widget build(BuildContext context) {
    final reason = this.reason;
    final unit = line.unit;
    final costRule = reason?.costRule(line.direction) ?? CostRule.forbidden;
    final current = line.currentOnHand;
    final error = line.error;
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: Key('adjustment-line-$index'),
      shape: error == null
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: colors.error),
              borderRadius: BorderRadius.circular(12),
            ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${index + 1}. ${line.title} (${line.sku})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: Key('line-$index-remove'),
                  tooltip: 'Quitar partida',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onRemove,
                ),
              ],
            ),
            if (reason == null)
              const Text('Elige un motivo para capturar la partida'),
            if (reason != null && reason.usesQuantity)
              QuantityField(
                key: Key('line-$index-quantity'),
                controller: line.quantity,
                precision: unit.precision,
                symbol: unit.symbol,
              ),
            if (reason != null && reason.usesDirection) ...[
              const SizedBox(height: 8),
              SegmentedButton<StockDirection>(
                key: Key('line-$index-direction'),
                emptySelectionAllowed: true,
                segments: [
                  for (final d in StockDirection.values)
                    ButtonSegment(value: d, label: Text(d.label)),
                ],
                selected: {?line.direction},
                onSelectionChanged: (s) =>
                    onDirection(s.isEmpty ? null : s.first),
              ),
            ],
            if (reason != null && reason.usesCountedQuantity) ...[
              Text(
                'Existencia actual: '
                '${current == null ? '—' : unit.format(current)}',
                key: Key('line-$index-current'),
              ),
              QuantityField(
                key: Key('line-$index-counted'),
                controller: line.counted,
                precision: unit.precision,
                symbol: unit.symbol,
                label: 'Cantidad contada',
                allowZero: true,
              ),
            ],
            if (canReadCosts && costRule != CostRule.forbidden)
              TextFormField(
                key: Key('line-$index-cost'),
                controller: line.cost,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: costRule == CostRule.required
                      ? 'Costo unitario'
                      : 'Costo unitario (opcional)',
                  prefixText: r'$ ',
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) {
                    return costRule == CostRule.required
                        ? 'Captura el costo unitario'
                        : null;
                  }
                  return costProblem(text);
                },
              ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                key: Key('line-$index-error'),
                style: TextStyle(color: colors.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
