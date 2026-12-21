import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Teclado numérico en pantalla de 3×4, con botones de al menos 64 dp para
/// pantallas táctiles de POS.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
    this.enabled = true,
  });

  static const double keySize = 72;

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    Widget digit(String d) => _PadKey(
      key: Key('pin-key-$d'),
      onPressed: enabled ? () => onDigit(d) : null,
      child: Text(d, style: const TextStyle(fontSize: 28)),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(mainAxisSize: MainAxisSize.min, children: [...row.map(digit)]),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PadKey(
              key: const Key('pin-key-clear'),
              tooltip: 'Limpiar',
              onPressed: enabled ? onClear : null,
              child: const Icon(Icons.clear_all),
            ),
            digit('0'),
            _PadKey(
              key: const Key('pin-key-backspace'),
              tooltip: 'Borrar',
              onPressed: enabled ? onBackspace : null,
              child: const Icon(Icons.backspace_outlined),
            ),
          ],
        ),
      ],
    );
  }

  /// Dígito de una tecla física (fila superior o teclado numérico), o `null`.
  static String? digitFor(LogicalKeyboardKey key) => _physicalDigits[key];

  static final Map<LogicalKeyboardKey, String> _physicalDigits = {
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };
}

class _PadKey extends StatelessWidget {
  const _PadKey({
    super.key,
    required this.onPressed,
    required this.child,
    this.tooltip,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox.square(
        dimension: PinPad.keySize,
        // Sin foco propio: el foco se queda en el área del PIN y el teclado
        // físico sigue funcionando después de tocar una tecla.
        child: ExcludeFocus(
          child: FilledButton.tonal(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
            ),
            child: child,
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}
