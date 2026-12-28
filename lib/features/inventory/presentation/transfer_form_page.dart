import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/variant_picker_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';

class _TransferLine {
  _TransferLine({
    required this.variantId,
    required this.title,
    required this.sku,
    required this.unit,
    this.available,
    String quantity = '',
  }) : quantity = TextEditingController(text: quantity);

  final String variantId;
  final String title;
  final String sku;
  final StockUnit unit;

  /// Disponible en el origen al elegir la variante.
  Decimal? available;
  final TextEditingController quantity;
  String? error;
}

/// Alta (`/inventory/transfers/new`) y edición de un borrador
/// (`/inventory/transfers/:id/edit`). El destino excluye el origen y las
/// partidas se eligen del origen con su disponible. El alta cierra con el id;
/// la edición, con `true`.
class TransferFormPage extends ConsumerStatefulWidget {
  const TransferFormPage({super.key, this.transferId});

  final String? transferId;

  @override
  ConsumerState<TransferFormPage> createState() => _TransferFormPageState();
}

class _TransferFormPageState extends ConsumerState<TransferFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _notes = TextEditingController();
  final List<_TransferLine> _lines = [];
  String? _sourceId;
  String? _destinationId;
  bool _loading = false;
  String? _loadError;
  bool _saving = false;

  bool get _editing => widget.transferId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.quantity.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final t = await ref.read(transfersApiProvider).get(widget.transferId!);
      if (!mounted) return;
      if (t.status != TransferStatus.draft) {
        setState(() {
          _loading = false;
          _loadError = 'Solo se puede editar una transferencia en borrador.';
        });
        return;
      }
      setState(() {
        _loading = false;
        _sourceId = t.source.id;
        _destinationId = t.destination.id;
        _notes.text = t.notes ?? '';
        for (final item in t.items) {
          _lines.add(
            _TransferLine(
              variantId: item.variant.id,
              title: '${item.product.name} · ${item.variant.name}',
              sku: item.variant.sku,
              unit: item.unit,
              quantity: quantityToInput(item.quantity, item.unit.precision),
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

  void _changeSource(String? id) {
    if (id == _sourceId) return;
    setState(() {
      _sourceId = id;
      if (_destinationId == id) _destinationId = null;
      for (final line in _lines) {
        line.available = null;
      }
    });
  }

  Future<void> _addLine() async {
    final sourceId = _sourceId;
    if (sourceId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige primero el almacén de origen')),
      );
      return;
    }
    final option = await VariantPickerDialog.show(
      context,
      warehouseId: sourceId,
      excludeVariantIds: {for (final l in _lines) l.variantId},
    );
    if (option == null || !mounted) return;
    setState(() {
      _lines.add(
        _TransferLine(
          variantId: option.variant.id,
          title: '${option.product.name} · ${option.variant.name}',
          sku: option.variant.sku,
          unit: option.unit,
          available: option.available,
        ),
      );
    });
  }

  void _removeLine(int index) {
    final line = _lines[index];
    setState(() => _lines.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => line.quantity.dispose(),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final valid = _formKey.currentState!.validate();
    if (_lines.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Agrega al menos una partida')),
      );
      return;
    }
    final sourceId = _sourceId;
    final destinationId = _destinationId;
    if (!valid || sourceId == null || destinationId == null) return;
    final draft = TransferDraft(
      sourceWarehouseId: sourceId,
      destinationWarehouseId: destinationId,
      notes: _notes.text,
      items: [
        for (final l in _lines)
          TransferDraftItem(
            variantId: l.variantId,
            quantity: parseQuantityInput(l.quantity.text, l.unit.precision)!,
            precision: l.unit.precision,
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
      final api = ref.read(transfersApiProvider);
      if (_editing) {
        await api.update(widget.transferId!, draft);
        messenger.showSnackBar(
          const SnackBar(content: Text('Transferencia guardada')),
        );
        navigator.pop(true);
      } else {
        final saved = await api.create(draft);
        messenger.showSnackBar(
          SnackBar(content: Text('Transferencia ${saved.folio} creada')),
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
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Editar transferencia' : 'Nueva transferencia'),
      ),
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
                    key: const Key('transfer-source'),
                    label: 'Origen',
                    value: _sourceId,
                    onChanged: _changeSource,
                  ),
                  const SizedBox(height: 12),
                  WarehouseDropdown(
                    key: const Key('transfer-destination'),
                    label: 'Destino',
                    value: _destinationId,
                    excludeId: _sourceId,
                    onChanged: (id) => setState(() => _destinationId = id),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('transfer-notes'),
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
                        key: const Key('transfer-add-line'),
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
                    Card(
                      key: ObjectKey(line),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${index + 1}. ${line.title} '
                                    '(${line.sku})',
                                  ),
                                ),
                                IconButton(
                                  key: Key('transfer-line-$index-remove'),
                                  tooltip: 'Quitar partida',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: _saving
                                      ? null
                                      : () => _removeLine(index),
                                ),
                              ],
                            ),
                            Text(
                              'Disponible en el origen: '
                              '${line.available == null ? '—' : line.unit.format(line.available!)}',
                              key: Key('transfer-line-$index-available'),
                            ),
                            QuantityField(
                              key: Key('transfer-line-$index-quantity'),
                              controller: line.quantity,
                              precision: line.unit.precision,
                              symbol: line.unit.symbol,
                            ),
                            if (line.error != null)
                              Text(
                                line.error!,
                                style: TextStyle(color: colors.error),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const Key('transfer-save'),
                      onPressed: _saving ? null : _save,
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
