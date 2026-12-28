import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

final RegExp _codePattern = RegExp(r'^[a-z0-9_-]{1,16}$');

/// Almacenes (`/inventory/warehouses`, solo `warehouses.manage`): alta,
/// edición del nombre, predeterminado, desactivar y reactivar.
class WarehousesPage extends ConsumerStatefulWidget {
  const WarehousesPage({super.key});

  @override
  ConsumerState<WarehousesPage> createState() => _WarehousesPageState();
}

class _WarehousesPageState extends ConsumerState<WarehousesPage> {
  CatalogStatus _status = CatalogStatus.active;
  List<WarehouseInfo> _items = const [];
  bool _loading = false;
  String? _error;
  bool _busy = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ref.read(warehousesApiProvider).list(status: _status);
      if (!mounted || generation != _generation) return;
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

  /// Tras un cambio: la lista y los selectores de almacén se recargan.
  void _changed() {
    ref.invalidate(activeWarehousesProvider);
    _reload();
  }

  Future<void> _create() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _WarehouseDialog(),
    );
    if (saved == true && mounted) _changed();
  }

  Future<void> _edit(WarehouseInfo w) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _WarehouseDialog(warehouse: w),
    );
    if (saved == true && mounted) _changed();
  }

  Future<void> _toggleActive(WarehouseInfo w) async {
    final deactivate = w.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(deactivate ? 'Desactivar almacén' : 'Reactivar almacén'),
        content: Text(
          deactivate
              ? '${w.label} dejará de aparecer en existencias, ajustes y '
                    'transferencias nuevas.'
              : '${w.label} volverá a estar disponible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('warehouse-toggle-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(deactivate ? 'Desactivar' : 'Reactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final api = ref.read(warehousesApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await (deactivate ? api.deactivate(w.id) : api.reactivate(w.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            deactivate ? 'Almacén desactivado' : 'Almacén reactivado',
          ),
        ),
      );
      _changed();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(InventoryFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Almacenes')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('warehouses-new'),
        onPressed: _busy ? null : _create,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo almacén'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<CatalogStatus>(
                key: const Key('warehouses-status'),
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
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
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
    if (_items.isEmpty) return const Center(child: Text('No hay almacenes'));
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        for (final w in _items)
          ListTile(
            key: Key('warehouse-row-${w.id}'),
            title: Text(w.label),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sucursal ${w.branch.name}'),
                Wrap(
                  spacing: 8,
                  children: [
                    if (w.isDefault)
                      Chip(
                        label: const Text('Predeterminado'),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(color: colors.primary),
                        labelStyle: TextStyle(color: colors.primary),
                      ),
                    if (!w.isActive)
                      Chip(
                        label: const Text('Inactivo'),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(color: colors.outline),
                        labelStyle: TextStyle(color: colors.outline),
                      ),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('warehouse-edit-${w.id}'),
                  tooltip: 'Editar',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy ? null : () => _edit(w),
                ),
                IconButton(
                  key: Key('warehouse-toggle-${w.id}'),
                  tooltip: w.isActive ? 'Desactivar' : 'Reactivar',
                  icon: Icon(
                    w.isActive
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: _busy ? null : () => _toggleActive(w),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Alta (sin [warehouse]) o edición de un almacén. En la edición se cambia
/// el nombre y, si está activo y no es el predeterminado, se puede marcar
/// como predeterminado. Cierra con `true` si guardó.
class _WarehouseDialog extends ConsumerStatefulWidget {
  const _WarehouseDialog({this.warehouse});

  final WarehouseInfo? warehouse;

  @override
  ConsumerState<_WarehouseDialog> createState() => _WarehouseDialogState();
}

class _WarehouseDialogState extends ConsumerState<_WarehouseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _name;
  String? _branchId;
  bool _isDefault = false;
  bool _saving = false;
  String? _codeError;

  bool get _editing => widget.warehouse != null;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.warehouse?.code ?? '');
    _name = TextEditingController(text: widget.warehouse?.name ?? '');
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(warehousesApiProvider);
    final name = _name.text.trim();
    final current = widget.warehouse;
    setState(() {
      _saving = true;
      _codeError = null;
    });
    try {
      if (current == null) {
        await api.create(
          code: _code.text.trim().toLowerCase(),
          name: name,
          branchId: _branchId!,
          isDefault: _isDefault,
        );
        messenger.showSnackBar(const SnackBar(content: Text('Almacén creado')));
      } else {
        final rename = name != current.name;
        if (!rename && !_isDefault) {
          navigator.pop(false);
          return;
        }
        await api.update(
          current.id,
          name: rename ? name : null,
          makeDefault: _isDefault,
        );
        messenger.showSnackBar(
          const SnackBar(content: Text('Almacén guardado')),
        );
      }
      navigator.pop(true);
    } catch (e) {
      final failure = InventoryFailure.from(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (failure.code == 'warehouse_code_taken') {
          _codeError = failure.message;
        }
      });
      if (failure.code != 'warehouse_code_taken') {
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.warehouse;
    final canMarkDefault =
        current == null || (current.isActive && !current.isDefault);
    final branches = _editing
        ? const <BranchInfo>[]
        : ref.watch(branchesProvider).value ?? const <BranchInfo>[];
    return AlertDialog(
      title: Text(_editing ? 'Editar almacén' : 'Nuevo almacén'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('warehouse-code'),
                controller: _code,
                enabled: !_editing,
                decoration: InputDecoration(
                  labelText: 'Código',
                  helperText: _editing
                      ? null
                      : 'Minúsculas, números, - y _ (hasta 16)',
                  errorText: _codeError,
                ),
                validator: (value) {
                  if (_editing) return null;
                  final code = (value ?? '').trim().toLowerCase();
                  return _codePattern.hasMatch(code)
                      ? null
                      : 'Usa de 1 a 16 letras minúsculas, números, - o _';
                },
              ),
              TextFormField(
                key: const Key('warehouse-name'),
                controller: _name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
              ),
              if (!_editing)
                DropdownButtonFormField<String>(
                  key: const Key('warehouse-branch'),
                  initialValue: branches.any((b) => b.id == _branchId)
                      ? _branchId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sucursal'),
                  items: [
                    for (final b in branches)
                      DropdownMenuItem(value: b.id, child: Text(b.name)),
                  ],
                  validator: (v) => v == null ? 'Elige la sucursal' : null,
                  onChanged: (v) => setState(() => _branchId = v),
                ),
              if (canMarkDefault)
                CheckboxListTile(
                  key: const Key('warehouse-default'),
                  contentPadding: EdgeInsets.zero,
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v ?? false),
                  title: Text(
                    _editing
                        ? 'Marcar como predeterminado'
                        : 'Predeterminado de la sucursal',
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('warehouse-save'),
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
