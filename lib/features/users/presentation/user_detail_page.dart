import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/domain/pin_rules.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';
import 'package:cobros_front/features/users/presentation/user_form_page.dart';
import 'package:cobros_front/features/users/presentation/users_list_page.dart';
import 'package:cobros_front/features/users/presentation/users_providers.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Detalle de un usuario con las acciones que permite la sesión.
class UserDetailPage extends ConsumerStatefulWidget {
  const UserDetailPage({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<UserDetailPage> createState() => _UserDetailPageState();
}

class _UserDetailPageState extends ConsumerState<UserDetailPage> {
  bool _busy = false;

  void _refresh() => ref.invalidate(userDetailProvider(widget.userId));

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      _refresh();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(AuthFailure.from(e).message)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(UserDetail user) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => UserFormPage(user: user)));
    if (saved == true && mounted) _refresh();
  }

  Future<void> _toggleActive(UserDetail user) async {
    final deactivate = user.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(deactivate ? 'Desactivar usuario' : 'Reactivar usuario'),
        content: Text(
          deactivate
              ? '${user.username} ya no podrá iniciar sesión y se cerrarán '
                    'sus sesiones abiertas.'
              : '${user.username} podrá volver a iniciar sesión.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(deactivate ? 'Desactivar' : 'Reactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final api = ref.read(usersApiProvider);
    await _run(
      () => deactivate ? api.deactivate(user.id) : api.reactivate(user.id),
      deactivate ? 'Usuario desactivado' : 'Usuario reactivado',
    );
  }

  Future<void> _resetPin(UserDetail user) async {
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPinDialog(username: user.username),
    );
    if (pin == null || !mounted) return;
    await _run(
      () => ref.read(usersApiProvider).resetPin(user.id, pin),
      'PIN restablecido. ${user.username} deberá cambiarlo al entrar.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final detail = ref.watch(userDetailProvider(widget.userId));

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del usuario')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AuthFailure.from(e).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(userDetailProvider(widget.userId)),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (user) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              user.displayName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            UserStatusChips(user: user),
            const SizedBox(height: 8),
            _Field('Usuario', user.username),
            _Field('Número de empleado', user.employeeNumber ?? '—'),
            _Field('Sucursal', user.branch?.name ?? 'Sin sucursal'),
            _Field(
              'Roles',
              user.roles.isEmpty
                  ? 'Sin roles'
                  : user.roles.map((r) => r.name).join(', '),
            ),
            _Field('Último acceso', _date(user.lastLoginAt) ?? 'Nunca'),
            if (user.isLocked)
              _Field('Bloqueado hasta', _date(user.lockedUntil)!),
            if (user.deactivatedAt != null)
              _Field('Desactivado el', _date(user.deactivatedAt)!),
            _Field('Creado el', _date(user.createdAt)!),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (me?.can('users.update') ?? false)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _edit(user),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
                if (me?.can('users.reset_pin') ?? false)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _resetPin(user),
                    icon: const Icon(Icons.pin_outlined),
                    label: const Text('Restablecer PIN'),
                  ),
                if (me?.can('users.deactivate') ?? false)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _toggleActive(user),
                    icon: Icon(
                      user.isActive
                          ? Icons.person_off_outlined
                          : Icons.person_outline,
                    ),
                    label: Text(user.isActive ? 'Desactivar' : 'Reactivar'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String? _date(DateTime? value) =>
      value == null ? null : _dateFormat.format(value.toLocal());
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(value),
    );
  }
}

class _ResetPinDialog extends StatefulWidget {
  const _ResetPinDialog({required this.username});

  final String username;

  @override
  State<_ResetPinDialog> createState() => _ResetPinDialogState();
}

class _ResetPinDialogState extends State<_ResetPinDialog> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _accept() {
    final problem = validatePin(_pin.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(_pin.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Restablecer PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Escribe un PIN temporal para ${widget.username}. Se cerrarán sus '
            'sesiones y deberá cambiarlo al entrar.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reset-pin-field'),
            controller: _pin,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'PIN temporal',
              errorText: _error,
            ),
            onSubmitted: (_) => _accept(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _accept, child: const Text('Restablecer')),
      ],
    );
  }
}
