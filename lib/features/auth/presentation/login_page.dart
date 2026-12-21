import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/widgets/pin_dots.dart';
import 'package:cobros_front/features/auth/presentation/widgets/pin_pad.dart';

const int _pinLength = 6;

/// Login con usuario y PIN de 6 dígitos (teclado en pantalla o físico).
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _username = TextEditingController();
  final _usernameFocus = FocusNode(debugLabel: 'usuario');
  final _pinFocus = FocusNode(debugLabel: 'pin');
  String _pin = '';
  String? _organizationOverride;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _usernameFocus.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  String get _organizationCode =>
      _organizationOverride ??
      ref.read(organizationCodeProvider).value ??
      AppConfig.organizationCode;

  void _addDigit(String digit) {
    if (_submitting || _pin.length >= _pinLength) return;
    setState(() => _pin += digit);
    if (_pin.length == _pinLength) _submit();
  }

  void _backspace() {
    if (_submitting || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _clear() {
    if (_submitting) return;
    setState(() => _pin = '');
  }

  /// Teclado físico: solo llega aquí cuando el campo Usuario no tiene el
  /// foco, porque los usernames admiten dígitos.
  void _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return;
    final digit = PinPad.digitFor(event.logicalKey);
    if (digit != null) {
      _addDigit(digit);
    } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
    }
  }

  Future<void> _submit() async {
    final username = _username.text.trim().toLowerCase();
    if (username.isEmpty) {
      setState(() {
        _pin = '';
        _error = 'Escribe tu usuario';
      });
      _usernameFocus.requestFocus();
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .login(_organizationCode, username, _pin);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _pin = '';
      _error = failure?.message;
    });
  }

  Future<void> _changeOrganization() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => _OrganizationDialog(initial: _organizationCode),
    );
    if (code != null && mounted) {
      setState(() {
        _organizationOverride = code;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(organizationCodeProvider);
    final auth = ref.watch(authControllerProvider);
    final notice = _error ?? (auth is Unauthenticated ? auth.message : null);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Iniciar sesión', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Organización: $_organizationCode'),
                      const Text(' · '),
                      TextButton(
                        onPressed: _submitting ? null : _changeOrganization,
                        child: const Text('Cambiar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('login-username'),
                    controller: _username,
                    focusNode: _usernameFocus,
                    autofocus: true,
                    enabled: !_submitting,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Usuario',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    // Enter pasa al PIN.
                    onSubmitted: (_) => _pinFocus.requestFocus(),
                  ),
                  const SizedBox(height: 24),
                  KeyboardListener(
                    focusNode: _pinFocus,
                    onKeyEvent: _onKey,
                    child: GestureDetector(
                      onTap: _pinFocus.requestFocus,
                      child: Column(
                        children: [
                          Text('PIN', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 12),
                          PinDots(filled: _pin.length),
                          SizedBox(
                            height: 48,
                            child: Center(
                              child: _submitting
                                  ? const SizedBox.square(
                                      dimension: 24,
                                      child: CircularProgressIndicator(),
                                    )
                                  : null,
                            ),
                          ),
                          PinPad(
                            enabled: !_submitting,
                            onDigit: (d) {
                              _pinFocus.requestFocus();
                              _addDigit(d);
                            },
                            onBackspace: _backspace,
                            onClear: _clear,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      notice,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () => context.push('/status'),
                    icon: const Icon(Icons.monitor_heart_outlined),
                    label: const Text('Estado del sistema'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrganizationDialog extends StatefulWidget {
  const _OrganizationDialog({required this.initial});

  final String initial;

  @override
  State<_OrganizationDialog> createState() => _OrganizationDialogState();
}

class _OrganizationDialogState extends State<_OrganizationDialog> {
  static final _pattern = RegExp(r'^[a-z0-9-]{3,32}$');

  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _accept() {
    final code = _controller.text.trim().toLowerCase();
    if (!_pattern.hasMatch(code)) {
      setState(() => _error = 'De 3 a 32 letras minúsculas, números o guiones');
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cambiar organización'),
      content: TextField(
        key: const Key('organization-code'),
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Código de organización',
          errorText: _error,
        ),
        onSubmitted: (_) => _accept(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _accept, child: const Text('Aceptar')),
      ],
    );
  }
}
