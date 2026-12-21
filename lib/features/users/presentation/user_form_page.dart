import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/domain/pin_rules.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

final RegExp _usernamePattern = RegExp(r'^[a-z0-9._-]{3,32}$');
final RegExp _employeeNumberPattern = RegExp(r'^[A-Za-z0-9-]{1,20}$');

/// Alta de usuario o, con [user], edición de sus datos y roles. Al guardar
/// cierra la pantalla con `true`.
class UserFormPage extends ConsumerStatefulWidget {
  const UserFormPage({super.key, this.user});

  /// `null` en el alta.
  final UserDetail? user;

  @override
  ConsumerState<UserFormPage> createState() => _UserFormPageState();
}

class _UserFormPageState extends ConsumerState<UserFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _username = TextEditingController(text: widget.user?.username);
  late final _firstName = TextEditingController(text: widget.user?.firstName);
  late final _lastName = TextEditingController(text: widget.user?.lastName);
  late final _employeeNumber = TextEditingController(
    text: widget.user?.employeeNumber,
  );
  final _temporaryPin = TextEditingController();
  late String? _branchId = widget.user?.branch?.id;
  late final Set<String> _roleIds = {...?widget.user?.roles.map((r) => r.id)};
  bool _saving = false;
  String? _rolesError;

  bool get _isEdit => widget.user != null;

  @override
  void dispose() {
    _username.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _employeeNumber.dispose();
    _temporaryPin.dispose();
    super.dispose();
  }

  static String? _required(String? value, String label, {int max = 80}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Escribe $label';
    if (text.length > max) return 'Máximo $max caracteres';
    return null;
  }

  Future<void> _save() async {
    final validForm = _formKey.currentState!.validate();
    setState(
      () => _rolesError = _roleIds.isEmpty ? 'Elige al menos un rol' : null,
    );
    if (!validForm || _roleIds.isEmpty) return;

    final api = ref.read(usersApiProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        final changes = _changes(widget.user!);
        if (changes.isEmpty) {
          messenger.showSnackBar(const SnackBar(content: Text('Sin cambios')));
          navigator.pop(false);
          return;
        }
        await api.update(widget.user!.id, changes);
        messenger.showSnackBar(
          const SnackBar(content: Text('Usuario actualizado')),
        );
      } else {
        await api.create(
          NewUser(
            username: _username.text.trim().toLowerCase(),
            temporaryPin: _temporaryPin.text,
            firstName: _firstName.text.trim(),
            lastName: _lastName.text.trim(),
            employeeNumber: _employeeNumber.text.trim(),
            branchId: _branchId!,
            roleIds: _roleIds.toList(),
          ),
        );
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Usuario creado. Deberá cambiar el PIN temporal al entrar.',
            ),
          ),
        );
      }
      navigator.pop(true);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
      if (mounted) setState(() => _saving = false);
    }
  }

  UserChanges _changes(UserDetail user) {
    String? changed(TextEditingController c, String? before) {
      final value = c.text.trim();
      return value == (before ?? '') ? null : value;
    }

    final roles = user.roles.map((r) => r.id).toSet();
    final rolesChanged =
        roles.length != _roleIds.length || !roles.containsAll(_roleIds);
    return UserChanges(
      firstName: changed(_firstName, user.firstName),
      lastName: changed(_lastName, user.lastName),
      employeeNumber: changed(_employeeNumber, user.employeeNumber),
      branchId: _branchId == user.branch?.id ? null : _branchId,
      roleIds: rolesChanged ? _roleIds.toList() : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final branches = ref.watch(branchesProvider);
    final roles = ref.watch(rolesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Editar usuario' : 'Nuevo usuario')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('user-username'),
              controller: _username,
              enabled: !_isEdit,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Usuario',
                helperText: '3 a 32: letras minúsculas, números, . _ -',
              ),
              validator: (value) {
                if (_isEdit) return null;
                final text = value?.trim().toLowerCase() ?? '';
                return _usernamePattern.hasMatch(text)
                    ? null
                    : 'De 3 a 32 letras minúsculas, números, puntos o guiones';
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('user-first-name'),
              controller: _firstName,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: (v) => _required(v, 'el nombre'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('user-last-name'),
              controller: _lastName,
              decoration: const InputDecoration(labelText: 'Apellidos'),
              validator: (v) => _required(v, 'los apellidos'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('user-employee-number'),
              controller: _employeeNumber,
              decoration: const InputDecoration(
                labelText: 'Número de empleado',
              ),
              validator: (value) =>
                  _employeeNumberPattern.hasMatch(value?.trim() ?? '')
                  ? null
                  : 'De 1 a 20 letras, números o guiones',
            ),
            const SizedBox(height: 12),
            branches.when(
              data: (items) => DropdownButtonFormField<String>(
                key: const Key('user-branch'),
                initialValue: items.any((b) => b.id == _branchId)
                    ? _branchId
                    : null,
                decoration: const InputDecoration(labelText: 'Sucursal'),
                items: [
                  for (final b in items)
                    DropdownMenuItem(value: b.id, child: Text(b.name)),
                ],
                onChanged: (value) => setState(() => _branchId = value),
                validator: (value) =>
                    value == null ? 'Elige una sucursal' : null,
              ),
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(AuthFailure.from(e).message),
            ),
            const SizedBox(height: 16),
            Text('Roles', style: Theme.of(context).textTheme.titleMedium),
            roles.when(
              data: (items) => Column(
                children: [
                  for (final role in items)
                    CheckboxListTile(
                      value: _roleIds.contains(role.id),
                      title: Text(role.name),
                      subtitle: role.description == null
                          ? null
                          : Text(role.description!),
                      onChanged: (checked) => setState(() {
                        checked == true
                            ? _roleIds.add(role.id)
                            : _roleIds.remove(role.id);
                      }),
                    ),
                ],
              ),
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(AuthFailure.from(e).message),
            ),
            if (_rolesError != null)
              Text(
                _rolesError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!_isEdit) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('user-temporary-pin'),
                controller: _temporaryPin,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'PIN temporal',
                  helperText: 'El usuario lo cambiará en su primer inicio',
                ),
                validator: (value) => validatePin(value ?? ''),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_isEdit ? 'Guardar cambios' : 'Crear usuario'),
            ),
          ],
        ),
      ),
    );
  }
}
