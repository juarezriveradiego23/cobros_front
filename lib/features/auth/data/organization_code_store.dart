import 'package:cobros_front/core/database/app_database.dart';

/// Último código de organización con el que se inició sesión en este equipo
/// (tabla `device_config`).
class OrganizationCodeStore {
  OrganizationCodeStore(this._db);

  static const String key = 'auth.organization_code';

  final AppDatabase _db;

  Future<String?> read() async {
    final row = await (_db.select(
      _db.deviceConfig,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> write(String code) async {
    await _db
        .into(_db.deviceConfig)
        .insertOnConflictUpdate(
          DeviceConfigCompanion.insert(key: key, value: code),
        );
  }
}
