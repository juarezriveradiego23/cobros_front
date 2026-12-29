import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';

/// Clave de `device_config` con el id del dispositivo.
const String deviceIdKey = 'device_id';

/// Id del dispositivo (UUID v4) guardado en `device_config`; se crea la
/// primera vez. Va en `deviceId` de `POST /sales` (design §13).
Future<String> loadDeviceId(AppDatabase db) async {
  final existing = await (db.select(
    db.deviceConfig,
  )..where((t) => t.key.equals(deviceIdKey))).getSingleOrNull();
  if (existing != null) return existing.value;
  final id = const Uuid().v4();
  // Si otra llamada lo creó al mismo tiempo, se conserva el primero.
  await db
      .into(db.deviceConfig)
      .insert(
        DeviceConfigCompanion.insert(key: deviceIdKey, value: id),
        mode: InsertMode.insertOrIgnore,
      );
  final row = await (db.select(
    db.deviceConfig,
  )..where((t) => t.key.equals(deviceIdKey))).getSingle();
  return row.value;
}

final deviceIdProvider = FutureProvider<String>(
  (ref) => loadDeviceId(ref.watch(appDatabaseProvider)),
);
