import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';

final healthApiProvider = Provider<HealthApi>(
  (ref) => HealthApi(ref.watch(dioProvider)),
);

final healthStatusProvider = FutureProvider<HealthStatus>(
  (ref) => ref.watch(healthApiProvider).fetch(),
);

/// Abre la base local y ejecuta una consulta trivial.
final localDbCheckProvider = FutureProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.deviceConfig.count().getSingle();
});
