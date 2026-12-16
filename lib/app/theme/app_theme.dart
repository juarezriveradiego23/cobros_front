// Se usa package:flutter/material.dart por decisión del proyecto, aunque
// Flutter 3.47+ lo marca como obsoleto en favor de package:material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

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
