import 'package:material_ui/material_ui.dart';

/// Puntos del PIN: uno lleno por cada dígito capturado. Nunca muestra los
/// dígitos.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled, this.length = 6});

  final int filled;
  final int length;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'PIN: $filled de $length dígitos',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < length; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? colors.primary : Colors.transparent,
                border: Border.all(color: colors.primary, width: 2),
              ),
            ),
        ],
      ),
    );
  }
}
