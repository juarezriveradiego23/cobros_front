import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Configuración local del dispositivo (pares clave/valor).
///
/// Tabla de infraestructura: solo valida que Drift genere código y abra la
/// base en todas las plataformas. Las tablas de negocio llegan después.
@DataClassName('DeviceConfigEntry')
class DeviceConfig extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [DeviceConfig])
class AppDatabase extends _$AppDatabase {
  /// Sin [executor] abre la base `cobros` del dispositivo. Los tests pasan
  /// `NativeDatabase.memory()`.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 1;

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
