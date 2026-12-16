import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/database/app_database.dart';

/// Base de datos local única para toda la app.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
