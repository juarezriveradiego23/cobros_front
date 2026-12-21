import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/pin_rules.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/widgets/pin_dots.dart';
import 'package:cobros_front/features/auth/presentation/widgets/pin_pad.dart';

const int _pinLength = 6;

enum _Step { current, fresh, confirm }

/// Cambio obligatorio de PIN en tres pasos: actual, nuevo y confirmación.
class ChangePinPage extends ConsumerStatefulWidget {
  const ChangePinPage({super.key});

  @override
  ConsumerState<ChangePinPage> createState() => _ChangePinPageState();
}

class _ChangePinPageState extends ConsumerState<ChangePinPage> {
  final _focus = FocusNode(debugLabel: 'pin');
  _Step _step = _Step.current;
  String _pin = '';
  String _currentPin = '';
  String _newPin = '';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static String _prompt(_Step step) => switch (step) {
    _Step.current => 'Escribe tu PIN actual',
    _Step.fresh => 'Escribe tu PIN nuevo',
    _Step.confirm => 'Confirma tu PIN nuevo',
  };

  static String _detail(_Step step, {required bool temporary}) =>
      switch (step) {
        _Step.current =>
          temporary
              ? 'Es el PIN con el que acabas de iniciar sesión (el PIN '
                    'temporal que te dio el administrador).'
              : 'Es el PIN con el que acabas de iniciar sesión.',
        _Step.fresh => 'Elige el PIN que usarás a partir de ahora.',
        _Step.confirm => 'Escribe otra vez el PIN nuevo para confirmarlo.',
      };

  /// Regresa al paso anterior y descarta lo capturado en él.
  void _goBack() {
    if (_submitting) return;
    setState(() {
      _pin = '';
      _error = null;
      switch (_step) {
        case _Step.current:
          break;
        case _Step.fresh:
          _currentPin = '';
          _step = _Step.current;
        case _Step.confirm:
          _newPin = '';
          _step = _Step.fresh;
      }
    });
  }

  void _addDigit(String digit) {
    if (_submitting || _pin.length >= _pinLength) return;
    setState(() => _pin += digit);
    if (_pin.length == _pinLength) _completeStep();
  }

  void _backspace() {
    if (_submitting || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _clear() {
    if (_submitting) return;
    setState(() => _pin = '');
  }

  void _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return;
    final digit = PinPad.digitFor(event.logicalKey);
    if (digit != null) {
      _addDigit(digit);
    } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
    }
  }

  void _completeStep() {
    final pin = _pin;
    switch (_step) {
      case _Step.current:
        setState(() {
          _currentPin = pin;
          _pin = '';
          _error = null;
          _step = _Step.fresh;
        });
      case _Step.fresh:
        final problem = validateNewPin(pin, _currentPin);
        setState(() {
          _pin = '';
          _error = problem;
          if (problem == null) {
            _newPin = pin;
            _step = _Step.confirm;
          }
        });
      case _Step.confirm:
        if (pin != _newPin) {
          setState(() {
            _pin = '';
            _newPin = '';
            _error = 'Los PIN no coinciden. Escribe el PIN nuevo otra vez.';
            _step = _Step.fresh;
          });
          return;
        }
        _submit();
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .changePin(_currentPin, _newPin);
    if (!mounted) return;
    if (failure == null) {
      context.go('/');
      return;
    }
    setState(() {
      _submitting = false;
      _pin = '';
      _newPin = '';
      _error = failure.message;
      if (failure.code == 'pin_policy_violation') {
        _step = _Step.fresh;
      } else {
        _currentPin = '';
        _step = _Step.current;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cambiar PIN'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: KeyboardListener(
                focusNode: _focus,
                autofocus: true,
                onKeyEvent: _onKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (user?.mustChangePin ?? false)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'Por seguridad, debes cambiar tu PIN antes de '
                          'continuar.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    Text(
                      'Paso ${_step.index + 1} de 3',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 160,
                      child: LinearProgressIndicator(
                        value: (_step.index + 1) / _Step.values.length,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(_prompt(_step), style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      _detail(_step, temporary: user?.mustChangePin ?? false),
                      textAlign: TextAlign.center,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        key: const Key('change-pin-error'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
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
                      onDigit: _addDigit,
                      onBackspace: _backspace,
                      onClear: _clear,
                    ),
                    if (_step != _Step.current) ...[
                      const SizedBox(height: 16),
                      Text(
                        'El PIN nuevo debe tener 6 dígitos, no puede ser '
                        'seis dígitos iguales ni una secuencia consecutiva.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        if (_step != _Step.current)
                          TextButton.icon(
                            key: const Key('change-pin-back'),
                            onPressed: _submitting ? null : _goBack,
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('Atrás'),
                          ),
                        TextButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => ref
                                    .read(authControllerProvider.notifier)
                                    .logout(),
                          icon: const Icon(Icons.logout),
                          label: const Text('Cerrar sesión'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
