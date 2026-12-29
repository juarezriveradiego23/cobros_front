import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Configuración local del dispositivo (pares clave/valor). Guarda, entre
/// otros, el `device_id` del POS (`lib/core/device/device_id.dart`).
@DataClassName('DeviceConfigEntry')
class DeviceConfig extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Carrito del POS por organización y usuario (design §16.3). `pendingKey` y
/// `pendingBody` son ambos nulos o ambos tienen valor (lo garantiza
/// `PosCartStore`). Ni el carrito ni el cuerpo pendiente llevan el PIN del
/// supervisor.
@DataClassName('PosCartRow')
class PosCarts extends Table {
  TextColumn get organizationId => text()();
  TextColumn get userId => text()();

  /// `Cart.toJson()`, versión 1.
  TextColumn get cartJson => text()();

  /// `Idempotency-Key` del cobro pendiente.
  TextColumn get pendingKey => text().nullable()();

  /// Cuerpo exacto de `POST /sales`, sin supervisor.
  TextColumn get pendingBody => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {organizationId, userId};
}

@DriftDatabase(tables: [DeviceConfig, PosCarts])
class AppDatabase extends _$AppDatabase {
  /// Sin [executor] abre la base `cobros` del dispositivo. Los tests pasan
  /// `NativeDatabase.memory()`.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  /// 1: `device_config`. 2: + `pos_carts`.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(posCarts);
    },
  );

  static QueryExecutor _open() {
    return driftDatabase(
      name: 'cobros',
      // Archivos en web/, descargados de la release de drift que coincide
      // con pubspec.lock (ver README).
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
