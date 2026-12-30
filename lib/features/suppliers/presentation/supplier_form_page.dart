import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_failure.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_providers.dart';
import 'package:cobros_front/features/suppliers/presentation/widgets/contacts_editor.dart';

/// Alta (`/suppliers/new`, cierra con el id) y detalle o edición
/// (`/suppliers/:id`) de un proveedor: datos, días de crédito y contactos;
/// Desactivar/Reactivar con confirmación. Sin `suppliers.manage` se muestra
/// de solo lectura.
class SupplierFormPage extends ConsumerStatefulWidget {
  const SupplierFormPage({super.key, this.supplierId});

  final String? supplierId;

  @override
  ConsumerState<SupplierFormPage> createState() => _SupplierFormPageState();
}

class _SupplierFormPageState extends ConsumerState<SupplierFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _legalName = TextEditingController();
  final _tradeName = TextEditingController();
  final _rfc = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _creditDays = TextEditingController(text: '0');
  final _notes = TextEditingController();
  final List<ContactEntry> _contacts = [];
  SupplierDetail? _supplier;
  bool _loading = false;
  String? _loadError;
  bool _saving = false;

  /// Error de la API junto al RFC (`invalid_rfc`, `supplier_rfc_taken`).
  String? _rfcError;

  bool get _editing => widget.supplierId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    for (final c in [
      _legalName,
      _tradeName,
      _rfc,
      _phone,
      _email,
      _address,
      _creditDays,
      _notes,
    ]) {
      c.dispose();
    }
    for (final c in _contacts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final s = await ref.read(suppliersApiProvider).get(widget.supplierId!);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _fill(s);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = SupplierFailure.from(e).message;
      });
    }
  }

  void _fill(SupplierDetail s) {
    _supplier = s;
    _legalName.text = s.legalName;
    _tradeName.text = s.tradeName ?? '';
    _rfc.text = s.rfc ?? '';
    _phone.text = s.phone ?? '';
    _email.text = s.email ?? '';
    _address.text = s.address ?? '';
    _creditDays.text = '${s.creditDays}';
    _notes.text = s.notes ?? '';
    final old = List.of(_contacts);
    _contacts
      ..clear()
      ..addAll([for (final c in s.contacts) ContactEntry(c.toDraft())]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }

  String? _rfcProblem(String? value) {
    final rfc = normalizeRfc(value ?? '');
    if (rfc.isEmpty) return null;
    return rfcProblem(rfc);
  }

  String? _creditDaysProblem(String? value) {
    final days = int.tryParse((value ?? '').trim());
    if (days == null || days < 0 || days > creditDaysMax) {
      return 'De 0 a $creditDaysMax días';
    }
    return null;
  }

  SupplierDraft _draft() => SupplierDraft(
    legalName: _legalName.text,
    tradeName: _tradeName.text,
    rfc: _rfc.text,
    phone: _phone.text,
    email: _email.text,
    address: _address.text,
    creditDays: int.parse(_creditDays.text.trim()),
    notes: _notes.text,
    contacts: [for (final c in _contacts) c.toDraft()],
  );

  Future<void> _save() async {
    setState(() => _rfcError = null);
    if (!_formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final draft = _draft();
    setState(() => _saving = true);
    try {
      final api = ref.read(suppliersApiProvider);
      if (_editing) {
        final saved = await api.update(widget.supplierId!, draft);
        if (!mounted) return;
        setState(() {
          _saving = false;
          _fill(saved);
        });
        ref.invalidate(supplierDetailProvider(saved.id));
        messenger.showSnackBar(
          const SnackBar(content: Text('Proveedor guardado')),
        );
      } else {
        final saved = await api.create(draft);
        messenger.showSnackBar(
          SnackBar(content: Text('Proveedor ${saved.displayName} creado')),
        );
        navigator.pop(saved.id);
      }
    } catch (e) {
      final failure = SupplierFailure.from(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (failure.code == 'invalid_rfc' ||
            failure.code == 'supplier_rfc_taken') {
          _rfcError = failure.message;
        }
      });
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> _toggleActive(SupplierDetail s) async {
    final deactivate = s.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          deactivate ? 'Desactivar proveedor' : 'Reactivar proveedor',
        ),
        content: Text(
          deactivate
              ? '${s.displayName} ya no aparecerá al elegir proveedor en '
                    'órdenes nuevas ni en recepciones directas. Sus órdenes '
                    'abiertas se pueden seguir recibiendo.'
              : '${s.displayName} volverá a aparecer al elegir proveedor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            key: const Key('supplier-status-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(deactivate ? 'Desactivar' : 'Reactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final api = ref.read(suppliersApiProvider);
      final saved = deactivate
          ? await api.deactivate(s.id)
          : await api.reactivate(s.id);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _supplier = saved;
      });
      ref.invalidate(supplierDetailProvider(saved.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            deactivate ? 'Proveedor desactivado' : 'Proveedor reactivado',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text(SupplierFailure.from(e).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage =
        ref.watch(currentUserProvider)?.can('suppliers.manage') ?? false;
    final String title;
    if (!_editing) {
      title = 'Nuevo proveedor';
    } else {
      title = canManage ? 'Editar proveedor' : 'Proveedor';
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(child: Text(_loadError!, textAlign: TextAlign.center))
          : _buildForm(canManage),
    );
  }

  Widget _buildForm(bool canManage) {
    final supplier = _supplier;
    final enabled = canManage && !_saving;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (supplier != null && !supplier.isActive)
            const Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                key: Key('supplier-inactive'),
                label: Text('Inactivo'),
              ),
            ),
          TextFormField(
            key: const Key('supplier-legal-name'),
            controller: _legalName,
            enabled: enabled,
            maxLength: legalNameMax,
            decoration: const InputDecoration(labelText: 'Razón social'),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Escribe la razón social' : null,
          ),
          TextFormField(
            key: const Key('supplier-trade-name'),
            controller: _tradeName,
            enabled: enabled,
            maxLength: tradeNameMax,
            decoration: const InputDecoration(
              labelText: 'Nombre comercial (opcional)',
            ),
          ),
          TextFormField(
            key: const Key('supplier-rfc'),
            controller: _rfc,
            enabled: enabled,
            maxLength: 13,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'RFC (opcional)',
              errorText: _rfcError,
              errorMaxLines: 3,
            ),
            validator: _rfcProblem,
            onChanged: (_) {
              if (_rfcError != null) setState(() => _rfcError = null);
            },
          ),
          TextFormField(
            key: const Key('supplier-phone'),
            controller: _phone,
            enabled: enabled,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
            validator: (v) => phoneProblem(v ?? ''),
          ),
          TextFormField(
            key: const Key('supplier-email'),
            controller: _email,
            enabled: enabled,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Correo (opcional)'),
            validator: (v) => emailProblem(v ?? ''),
          ),
          TextFormField(
            key: const Key('supplier-address'),
            controller: _address,
            enabled: enabled,
            maxLength: supplierAddressMax,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Dirección (opcional)',
            ),
          ),
          TextFormField(
            key: const Key('supplier-credit-days'),
            controller: _creditDays,
            enabled: enabled,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Días de crédito',
              helperText: '0 = contado',
            ),
            validator: _creditDaysProblem,
          ),
          TextFormField(
            key: const Key('supplier-notes'),
            controller: _notes,
            enabled: enabled,
            maxLength: supplierNotesMax,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Notas (opcional)'),
          ),
          const SizedBox(height: 12),
          ContactsEditor(
            contacts: _contacts,
            enabled: enabled,
            onChanged: () => setState(() {}),
          ),
          if (canManage) ...[
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 12,
              children: [
                if (supplier != null)
                  OutlinedButton(
                    key: Key(
                      supplier.isActive
                          ? 'supplier-deactivate'
                          : 'supplier-reactivate',
                    ),
                    onPressed: _saving ? null : () => _toggleActive(supplier),
                    child: Text(supplier.isActive ? 'Desactivar' : 'Reactivar'),
                  ),
                FilledButton(
                  key: const Key('supplier-save'),
                  onPressed: _saving ? null : _save,
                  child: const Text('Guardar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
