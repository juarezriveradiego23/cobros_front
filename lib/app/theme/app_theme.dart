import 'package:material_ui/material_ui.dart';

/// Temas Material 3 de la aplicación.
abstract final class AppTheme {
  static const Color _seed = Color(0xFF1565C0);

  static ThemeData get light => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _seed),
    useMaterial3: true,
  );

  static ThemeData get dark => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    ),
    useMaterial3: true,
  );
}
