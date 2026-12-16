import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('guarda y lee un registro de device_config', () async {
    await db
        .into(db.deviceConfig)
        .insert(
          DeviceConfigCompanion.insert(key: 'device_id', value: 'abc-123'),
        );

    final row = await (db.select(
      db.deviceConfig,
    )..where((t) => t.key.equals('device_id'))).getSingle();

    expect(row.value, 'abc-123');
    expect(row.updatedAt, isA<DateTime>());
  });

  test('la clave es primaria', () async {
    await db
        .into(db.deviceConfig)
        .insert(DeviceConfigCompanion.insert(key: 'k', value: '1'));
    await db
        .into(db.deviceConfig)
        .insertOnConflictUpdate(
          DeviceConfigCompanion.insert(key: 'k', value: '2'),
        );

    expect(await db.deviceConfig.count().getSingle(), 1);
    final row = await db.select(db.deviceConfig).getSingle();
    expect(row.value, '2');
  });
}
