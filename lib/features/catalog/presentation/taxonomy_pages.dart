import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/catalog_rules.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';

/// Categorías (`/catalog/categories`).
class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(taxonomyApiProvider);
    return _TaxonomyPage<CategoryInfo>(
      title: 'Categorías',
      newLabel: 'Nueva categoría',
      emptyText: 'No hay categorías',
      load: () => api.categories(status: CatalogStatus.all),
      titleOf: (c) => c.path,
      subtitleOf: (c) => 'Nivel ${c.depth}',
      isActive: (c) => c.isActive,
      edit: (context, all, item) => showDialog<bool>(
        context: context,
        builder: (_) => _CategoryDialog(all: all, category: item),
      ),
      toggle: (c) => c.isActive
          ? api.deactivateCategory(c.id)
          : api.reactivateCategory(c.id),
      onChanged: () => ref.invalidate(activeCategoriesProvider),
    );
  }
}

/// Marcas (`/catalog/brands`).
class BrandsPage extends ConsumerWidget {
  const BrandsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(taxonomyApiProvider);
    return _TaxonomyPage<BrandInfo>(
      title: 'Marcas',
      newLabel: 'Nueva marca',
      emptyText: 'No hay marcas',
      load: () => api.brands(status: CatalogStatus.all),
      titleOf: (b) => b.name,
      subtitleOf: (_) => null,
      isActive: (b) => b.isActive,
      edit: (context, _, item) => showDialog<bool>(
        context: context,
        builder: (_) => _BrandDialog(brand: item),
      ),
      toggle: (b) =>
          b.isActive ? api.deactivateBrand(b.id) : api.reactivateBrand(b.id),
      onChanged: () => ref.invalidate(activeBrandsProvider),
    );
  }
}

/// Unidades de medida (`/catalog/units`).
class UnitsPage extends ConsumerWidget {
  const UnitsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(taxonomyApiProvider);
    return _TaxonomyPage<UnitInfo>(
      title: 'Unidades',
      newLabel: 'Nueva unidad',
      emptyText: 'No hay unidades',
      load: () => api.units(status: CatalogStatus.all),
      titleOf: (u) => '${u.name} (${u.symbol})',
      subtitleOf: (u) => [
        'Código ${u.code}',
        u.allowsFraction
            ? 'Admite fracciones (${u.precision} decimales)'
            : 'Sin fracciones',
        if (u.satUnitKey != null) 'SAT ${u.satUnitKey}',
      ].join(' · '),
      isActive: (u) => u.isActive,
      edit: (context, _, item) => showDialog<bool>(
        context: context,
        builder: (_) => _UnitDialog(unit: item),
      ),
      toggle: (u) =>
          u.isActive ? api.deactivateUnit(u.id) : api.reactivateUnit(u.id),
      onChanged: () => ref.invalidate(activeUnitsProvider),
    );
  }
}

/// Lista con `status=all`, alta y edición en diálogo y Desactivar/Reactivar.
class _TaxonomyPage<T> extends StatefulWidget {
  const _TaxonomyPage({
    super.key,
    required this.title,
    required this.newLabel,
    required this.emptyText,
    required this.load,
    required this.titleOf,
    required this.subtitleOf,
    required this.isActive,
    required this.edit,
    required this.toggle,
    required this.onChanged,
  });

  final String title;
  final String newLabel;
  final String emptyText;
  final Future<List<T>> Function() load;
  final String Function(T) titleOf;
  final String? Function(T) subtitleOf;
  final bool Function(T) isActive;

  /// Abre el diálogo de alta (`item == null`) o edición; `true` si guardó.
  final Future<bool?> Function(BuildContext context, List<T> all, T? item) edit;
  final Future<Object?> Function(T) toggle;

  /// Invalida las listas de activos que usan el formulario y los filtros.
  final VoidCallback onChanged;

  @override
  State<_TaxonomyPage<T>> createState() => _TaxonomyPageState<T>();
}

class _TaxonomyPageState<T> extends State<_TaxonomyPage<T>> {
  List<T>? _items;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _error = null);
    try {
      final items = await widget.load();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = AuthFailure.from(e).message);
    }
  }

  Future<void> _edit(T? item) async {
    final saved = await widget.edit(context, _items ?? [], item);
    if (saved == true && mounted) {
      widget.onChanged();
      await _reload();
    }
  }

  Future<void> _toggle(T item) async {
    final messenger = ScaffoldMessenger.of(context);
    final wasActive = widget.isActive(item);
    setState(() => _busy = true);
    try {
      await widget.toggle(item);
      messenger.showSnackBar(
        SnackBar(content: Text(wasActive ? 'Desactivado' : 'Reactivado')),
      );
      widget.onChanged();
      await _reload();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _reload, child: const Text('Reintentar')),
          ],
        ),
      );
    } else if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      body = Center(child: Text(widget.emptyText));
    } else {
      final colors = Theme.of(context).colorScheme;
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final active = widget.isActive(item);
          final subtitle = widget.subtitleOf(item);
          return ListTile(
            title: Text(
              widget.titleOf(item),
              style: active ? null : TextStyle(color: colors.outline),
            ),
            subtitle: Text([?subtitle, if (!active) 'Inactiva'].join(' · ')),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Editar',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy ? null : () => _edit(item),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _toggle(item),
                  child: Text(active ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _edit(null),
        icon: const Icon(Icons.add),
        label: Text(widget.newLabel),
      ),
      body: body,
    );
  }
}

/// Guarda con [save] y muestra el error de la API en SnackBar.
Future<void> _submit(
  BuildContext context,
  Future<Object?> Function() save,
  void Function(bool saving) setSaving,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  setSaving(true);
  try {
    await save();
    navigator.pop(true);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(AuthFailure.from(e).message)),
    );
    setSaving(false);
  }
}

String? _validateName(String? value, {int max = taxonomyNameMax}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Escribe el nombre';
  return text.length > max ? 'Máximo $max caracteres' : null;
}

class _CategoryDialog extends ConsumerStatefulWidget {
  const _CategoryDialog({required this.all, this.category});

  final List<CategoryInfo> all;
  final CategoryInfo? category;

  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name);
  late String? _parentId = widget.category?.parentId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Padres posibles: activas, sin la propia ni sus subcategorías.
  List<CategoryInfo> get _parents {
    final excluded = <String>{?widget.category?.id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final c in widget.all) {
        if (c.parentId != null &&
            excluded.contains(c.parentId) &&
            excluded.add(c.id)) {
          grew = true;
        }
      }
    }
    return [
      for (final c in widget.all)
        if (c.isActive && !excluded.contains(c.id) && c.depth < 3) c,
    ];
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final api = ref.read(taxonomyApiProvider);
    final category = widget.category;
    final name = _name.text.trim();
    await _submit(context, () {
      if (category == null) {
        return api.createCategory(name: name, parentId: _parentId);
      }
      return api.updateCategory(
        category.id,
        name: name == category.name ? null : name,
        parentId: _parentId == category.parentId ? null : _parentId,
        clearParent: _parentId == null && category.parentId != null,
      );
    }, (saving) => setState(() => _saving = saving));
  }

  @override
  Widget build(BuildContext context) {
    final parents = _parents;
    return AlertDialog(
      title: Text(
        widget.category == null ? 'Nueva categoría' : 'Editar categoría',
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('category-name'),
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: _validateName,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: const Key('category-parent'),
              initialValue: parents.any((c) => c.id == _parentId)
                  ? _parentId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría padre'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Ninguna (raíz)'),
                ),
                for (final c in parents)
                  DropdownMenuItem(value: c.id, child: Text(c.path)),
              ],
              onChanged: (value) => setState(() => _parentId = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _BrandDialog extends ConsumerStatefulWidget {
  const _BrandDialog({this.brand});

  final BrandInfo? brand;

  @override
  ConsumerState<_BrandDialog> createState() => _BrandDialogState();
}

class _BrandDialogState extends ConsumerState<_BrandDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.brand?.name);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final api = ref.read(taxonomyApiProvider);
    final brand = widget.brand;
    final name = _name.text.trim();
    await _submit(
      context,
      () => brand == null
          ? api.createBrand(name)
          : api.updateBrand(brand.id, name),
      (saving) => setState(() => _saving = saving),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.brand == null ? 'Nueva marca' : 'Editar marca'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('brand-name'),
          controller: _name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre'),
          validator: _validateName,
          onFieldSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _UnitDialog extends ConsumerStatefulWidget {
  const _UnitDialog({this.unit});

  final UnitInfo? unit;

  @override
  ConsumerState<_UnitDialog> createState() => _UnitDialogState();
}

class _UnitDialogState extends ConsumerState<_UnitDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.unit?.code);
  late final _name = TextEditingController(text: widget.unit?.name);
  late final _symbol = TextEditingController(text: widget.unit?.symbol);
  late final _satUnitKey = TextEditingController(text: widget.unit?.satUnitKey);
  late bool _allowsFraction = widget.unit?.allowsFraction ?? false;
  late int _precision = widget.unit?.precision ?? 0;
  bool _saving = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _symbol.dispose();
    _satUnitKey.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final api = ref.read(taxonomyApiProvider);
    final unit = widget.unit;
    final name = _name.text.trim();
    final symbol = _symbol.text.trim();
    final sat = _satUnitKey.text.trim().toUpperCase();
    await _submit(context, () {
      if (unit == null) {
        return api.createUnit(
          code: _code.text.trim().toLowerCase(),
          name: name,
          symbol: symbol,
          allowsFraction: _allowsFraction,
          precision: _precision,
          satUnitKey: sat.isEmpty ? null : sat,
        );
      }
      return api.updateUnit(
        unit.id,
        name: name == unit.name ? null : name,
        symbol: symbol == unit.symbol ? null : symbol,
        allowsFraction: _allowsFraction == unit.allowsFraction
            ? null
            : _allowsFraction,
        precision: _precision == unit.precision ? null : _precision,
        satUnitKey: sat.isEmpty || sat == unit.satUnitKey ? null : sat,
        clearSatUnitKey: sat.isEmpty && unit.satUnitKey != null,
      );
    }, (saving) => setState(() => _saving = saving));
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.unit == null;
    return AlertDialog(
      title: Text(isNew ? 'Nueva unidad' : 'Editar unidad'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('unit-code'),
                controller: _code,
                enabled: isNew,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Código',
                  helperText: 'No se puede cambiar después',
                ),
                validator: (v) {
                  if (!isNew) return null;
                  final text = v?.trim().toLowerCase() ?? '';
                  return unitCodePattern.hasMatch(text)
                      ? null
                      : 'De 1 a 16 letras minúsculas, números, - o _';
                },
              ),
              TextFormField(
                key: const Key('unit-name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => _validateName(v, max: unitNameMax),
              ),
              TextFormField(
                key: const Key('unit-symbol'),
                controller: _symbol,
                decoration: const InputDecoration(labelText: 'Símbolo'),
                validator: (v) {
                  final text = v?.trim() ?? '';
                  if (text.isEmpty) return 'Escribe el símbolo';
                  return text.length > unitSymbolMax
                      ? 'Máximo $unitSymbolMax caracteres'
                      : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Admite fracciones'),
                value: _allowsFraction,
                onChanged: (value) => setState(() {
                  _allowsFraction = value;
                  _precision = value ? 3 : 0;
                }),
              ),
              DropdownButtonFormField<int>(
                key: ValueKey('unit-precision-$_allowsFraction'),
                initialValue: _precision,
                decoration: const InputDecoration(labelText: 'Decimales'),
                items: [
                  for (final p in _allowsFraction ? const [1, 2, 3] : const [0])
                    DropdownMenuItem(value: p, child: Text('$p')),
                ],
                onChanged: (value) => setState(() => _precision = value ?? 0),
              ),
              TextFormField(
                key: const Key('unit-sat'),
                controller: _satUnitKey,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Clave SAT de unidad (opcional)',
                ),
                validator: (v) {
                  final text = v?.trim().toUpperCase() ?? '';
                  return text.isEmpty || satUnitKeyPattern.hasMatch(text)
                      ? null
                      : satUnitKeyRuleMessage;
                },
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
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
