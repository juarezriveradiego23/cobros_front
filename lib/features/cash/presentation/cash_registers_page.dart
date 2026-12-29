import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Todas las cajas, también las inactivas (exige `cash_registers.manage`).
final allCashRegistersProvider =
    FutureProvider.autoDispose<List<CashRegisterView>>(
      (ref) => ref.watch(cashApiProvider).registers(includeInactive: true),
    );

/// Cajas (`/cash/registers`): sucursal, almacén, estado y sesión abierta;
/// alta, edición (nombre y almacén), desactivar y reactivar.
class CashRegistersPage extends ConsumerWidget {
  const CashRegistersPage({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    CashRegisterView? register,
  ]) async {
    final saved = await showDialog<CashRegisterView>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CashRegisterFormDialog(register: register),
    );
    if (saved != null) ref.invalidate(allCashRegistersProvider);
  }

  Future<void> _setActive(
    BuildContext context,
    WidgetRef ref,
    CashRegisterView register,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = !register.isActive;
    try {
      await ref.read(cashApiProvider).setRegisterActive(register.id, active);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${register.name} ${active ? 'reactivada' : 'desactivada'}',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(SalesFailure.from(e).message)),
      );
    }
    ref
      ..invalidate(allCashRegistersProvider)
      ..invalidate(activeCashRegistersProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registers = ref.watch(allCashRegistersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cajas')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('registers-new'),
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nueva caja'),
      ),
      body: switch (registers) {
        AsyncData(:final value) when value.isEmpty => const Center(
          child: Text('No hay cajas'),
        ),
        AsyncData(:final value) => ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final r in value)
              ListTile(
                key: Key('register-row-${r.id}'),
                title: Text('${r.name} (${r.code})'),
                subtitle: Text(
                  '${r.branch.name} · ${r.warehouse.name}'
                  '${r.openSession == null ? '' : ' · Abierta por ${r.openSession!.cashier.displayName}'}',
                ),
                trailing: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DocumentStatusChip(
                      label: r.isActive ? 'Activa' : 'Inactiva',
                      highlight: r.isActive,
                    ),
                    IconButton(
                      key: Key('register-edit-${r.id}'),
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _edit(context, ref, r),
                    ),
                    TextButton(
                      key: Key('register-toggle-${r.id}'),
                      onPressed: () => _setActive(context, ref, r),
                      child: Text(r.isActive ? 'Desactivar' : 'Reactivar'),
                    ),
                  ],
                ),
              ),
          ],
        ),
        AsyncError(:final error) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(SalesFailure.from(error).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => ref.invalidate(allCashRegistersProvider),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// Alta (código, nombre, sucursal y almacén) o edición (nombre y almacén) de
/// una caja. Los errores de la API salen junto al campo. Cierra con la caja
/// guardada.
class CashRegisterFormDialog extends ConsumerStatefulWidget {
  const CashRegisterFormDialog({super.key, this.register});

  final CashRegisterView? register;

  @override
  ConsumerState<CashRegisterFormDialog> createState() =>
      _CashRegisterFormDialogState();
}

class _CashRegisterFormDialogState
    extends ConsumerState<CashRegisterFormDialog> {
  static final RegExp _codePattern = RegExp(r'^[a-z0-9_-]{1,16}$');

  late final TextEditingController _code;
  late final TextEditingController _name;
  String? _branchId;
  String? _warehouseId;
  String? _codeError;
  String? _warehouseError;
  String? _error;
  bool _saving = false;

  bool get _isNew => widget.register == null;

  @override
  void initState() {
    super.initState();
    final r = widget.register;
    _code = TextEditingController(text: r?.code ?? '');
    _name = TextEditingController(text: r?.name ?? '');
    _branchId = r?.branch.id;
    _warehouseId = r?.warehouse.id;
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _codeError = null;
      _warehouseError = null;
      _error = null;
    });
    final draft = CashRegisterDraft(
      code: _code.text.trim().toLowerCase(),
      name: _name.text.trim(),
      branchId: _branchId,
      warehouseId: _warehouseId,
    );
    final api = ref.read(cashApiProvider);
    try {
      final saved = _isNew
          ? await api.createRegister(draft)
          : await api.updateRegister(widget.register!.id, draft);
      navigator.pop(saved);
    } catch (e) {
      final failure = SalesFailure.from(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        switch (failure.code) {
          case 'cash_register_code_taken':
            _codeError = failure.message;
          case 'invalid_warehouse' || 'warehouse_not_found':
            _warehouseError = failure.message;
          default:
            _error = failure.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final warehouses =
        ref.watch(activeWarehousesProvider).value ?? const <WarehouseInfo>[];
    final branches = <String, WarehouseBranch>{
      for (final w in warehouses) w.branch.id: w.branch,
    };
    final branchWarehouses = [
      for (final w in warehouses)
        if (w.branch.id == _branchId) w,
    ];
    final name = _name.text.trim();
    final code = _code.text.trim().toLowerCase();
    final canSave =
        !_saving &&
        name.isNotEmpty &&
        name.length <= 60 &&
        (!_isNew || (_codePattern.hasMatch(code) && _branchId != null));
    final error = _error;

    return AlertDialog(
      title: Text(_isNew ? 'Nueva caja' : 'Editar caja'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isNew)
              TextField(
                key: const Key('register-code'),
                controller: _code,
                decoration: InputDecoration(
                  labelText: 'Código',
                  helperText: 'Minúsculas, números, - o _ (p. ej. caja-2)',
                  errorText: _codeError,
                ),
                onChanged: (_) => setState(() => _codeError = null),
              ),
            TextField(
              key: const Key('register-name'),
              controller: _name,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Nombre'),
              onChanged: (_) => setState(() {}),
            ),
            if (_isNew)
              DropdownButtonFormField<String>(
                key: const Key('register-branch'),
                initialValue: branches.containsKey(_branchId)
                    ? _branchId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sucursal'),
                items: [
                  for (final b in branches.values)
                    DropdownMenuItem(value: b.id, child: Text(b.name)),
                ],
                onChanged: (value) => setState(() {
                  _branchId = value;
                  _warehouseId = null;
                }),
              ),
            DropdownButtonFormField<String?>(
              key: ValueKey('register-warehouse-$_branchId'),
              initialValue: branchWarehouses.any((w) => w.id == _warehouseId)
                  ? _warehouseId
                  : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Almacén',
                helperText: _isNew
                    ? 'Sin elegir, el predeterminado de la sucursal'
                    : null,
                errorText: _warehouseError,
                errorMaxLines: 3,
              ),
              items: [
                for (final w in branchWarehouses)
                  DropdownMenuItem(value: w.id, child: Text(w.label)),
              ],
              onChanged: (value) => setState(() {
                _warehouseId = value;
                _warehouseError = null;
              }),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                key: const Key('register-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('register-save'),
          onPressed: canSave ? _save : null,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
