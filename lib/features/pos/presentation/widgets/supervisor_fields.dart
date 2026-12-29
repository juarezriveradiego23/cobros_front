import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';

final RegExp _usernamePattern = RegExp(r'^[a-z0-9._-]{3,32}$');
final RegExp _pinPattern = RegExp(r'^[0-9]{6}$');

/// Usuario y PIN capturados, o `null` si no tienen la forma que pide la API.
SupervisorCredentials? supervisorFrom(String username, String pin) {
  final user = username.trim().toLowerCase();
  if (!_usernamePattern.hasMatch(user) || !_pinPattern.hasMatch(pin)) {
    return null;
  }
  return SupervisorCredentials(username: user, pin: pin);
}

/// Usuario y PIN (6 dígitos, oculto) del supervisor que autoriza. El PIN
/// solo vive en el controlador del campo; nunca se guarda.
class SupervisorFields extends StatelessWidget {
  const SupervisorFields({
    super.key,
    required this.username,
    required this.pin,
    this.title = 'Autorización del supervisor',
    this.pinError,
    this.onChanged,
    this.enabled = true,
    this.keyPrefix = 'supervisor',
  });

  final TextEditingController username;
  final TextEditingController pin;
  final String title;

  /// Mensaje del servidor debajo del PIN.
  final String? pinError;
  final VoidCallback? onChanged;
  final bool enabled;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        TextField(
          key: Key('$keyPrefix-username'),
          controller: username,
          enabled: enabled,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Usuario'),
          onChanged: (_) => onChanged?.call(),
        ),
        TextField(
          key: Key('$keyPrefix-pin'),
          controller: pin,
          enabled: enabled,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'PIN',
            errorText: pinError,
            errorMaxLines: 3,
            counterText: '',
          ),
          onChanged: (_) => onChanged?.call(),
        ),
      ],
    );
  }
}
