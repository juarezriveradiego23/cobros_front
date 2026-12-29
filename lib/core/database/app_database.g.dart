// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $DeviceConfigTable extends DeviceConfig
    with TableInfo<$DeviceConfigTable, DeviceConfigEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeviceConfigTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'device_config';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeviceConfigEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  DeviceConfigEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeviceConfigEntry(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $DeviceConfigTable createAlias(String alias) {
    return $DeviceConfigTable(attachedDatabase, alias);
  }
}

class DeviceConfigEntry extends DataClass
    implements Insertable<DeviceConfigEntry> {
  final String key;
  final String value;
  final DateTime updatedAt;
  const DeviceConfigEntry({
    required this.key,
    required this.value,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  DeviceConfigCompanion toCompanion(bool nullToAbsent) {
    return DeviceConfigCompanion(
      key: Value(key),
      value: Value(value),
      updatedAt: Value(updatedAt),
    );
  }

  factory DeviceConfigEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeviceConfigEntry(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  DeviceConfigEntry copyWith({
    String? key,
    String? value,
    DateTime? updatedAt,
  }) => DeviceConfigEntry(
    key: key ?? this.key,
    value: value ?? this.value,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  DeviceConfigEntry copyWithCompanion(DeviceConfigCompanion data) {
    return DeviceConfigEntry(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeviceConfigEntry(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeviceConfigEntry &&
          other.key == this.key &&
          other.value == this.value &&
          other.updatedAt == this.updatedAt);
}

class DeviceConfigCompanion extends UpdateCompanion<DeviceConfigEntry> {
  final Value<String> key;
  final Value<String> value;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const DeviceConfigCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DeviceConfigCompanion.insert({
    required String key,
    required String value,
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<DeviceConfigEntry> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DeviceConfigCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return DeviceConfigCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeviceConfigCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PosCartsTable extends PosCarts
    with TableInfo<$PosCartsTable, PosCartRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PosCartsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _organizationIdMeta = const VerificationMeta(
    'organizationId',
  );
  @override
  late final GeneratedColumn<String> organizationId = GeneratedColumn<String>(
    'organization_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cartJsonMeta = const VerificationMeta(
    'cartJson',
  );
  @override
  late final GeneratedColumn<String> cartJson = GeneratedColumn<String>(
    'cart_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pendingKeyMeta = const VerificationMeta(
    'pendingKey',
  );
  @override
  late final GeneratedColumn<String> pendingKey = GeneratedColumn<String>(
    'pending_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pendingBodyMeta = const VerificationMeta(
    'pendingBody',
  );
  @override
  late final GeneratedColumn<String> pendingBody = GeneratedColumn<String>(
    'pending_body',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    organizationId,
    userId,
    cartJson,
    pendingKey,
    pendingBody,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pos_carts';
  @override
  VerificationContext validateIntegrity(
    Insertable<PosCartRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('organization_id')) {
      context.handle(
        _organizationIdMeta,
        organizationId.isAcceptableOrUnknown(
          data['organization_id']!,
          _organizationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_organizationIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('cart_json')) {
      context.handle(
        _cartJsonMeta,
        cartJson.isAcceptableOrUnknown(data['cart_json']!, _cartJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_cartJsonMeta);
    }
    if (data.containsKey('pending_key')) {
      context.handle(
        _pendingKeyMeta,
        pendingKey.isAcceptableOrUnknown(data['pending_key']!, _pendingKeyMeta),
      );
    }
    if (data.containsKey('pending_body')) {
      context.handle(
        _pendingBodyMeta,
        pendingBody.isAcceptableOrUnknown(
          data['pending_body']!,
          _pendingBodyMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {organizationId, userId};
  @override
  PosCartRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PosCartRow(
      organizationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}organization_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      cartJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cart_json'],
      )!,
      pendingKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pending_key'],
      ),
      pendingBody: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pending_body'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $PosCartsTable createAlias(String alias) {
    return $PosCartsTable(attachedDatabase, alias);
  }
}

class PosCartRow extends DataClass implements Insertable<PosCartRow> {
  final String organizationId;
  final String userId;

  /// `Cart.toJson()`, versión 1.
  final String cartJson;

  /// `Idempotency-Key` del cobro pendiente.
  final String? pendingKey;

  /// Cuerpo exacto de `POST /sales`, sin supervisor.
  final String? pendingBody;
  final DateTime updatedAt;
  const PosCartRow({
    required this.organizationId,
    required this.userId,
    required this.cartJson,
    this.pendingKey,
    this.pendingBody,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['organization_id'] = Variable<String>(organizationId);
    map['user_id'] = Variable<String>(userId);
    map['cart_json'] = Variable<String>(cartJson);
    if (!nullToAbsent || pendingKey != null) {
      map['pending_key'] = Variable<String>(pendingKey);
    }
    if (!nullToAbsent || pendingBody != null) {
      map['pending_body'] = Variable<String>(pendingBody);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  PosCartsCompanion toCompanion(bool nullToAbsent) {
    return PosCartsCompanion(
      organizationId: Value(organizationId),
      userId: Value(userId),
      cartJson: Value(cartJson),
      pendingKey: pendingKey == null && nullToAbsent
          ? const Value.absent()
          : Value(pendingKey),
      pendingBody: pendingBody == null && nullToAbsent
          ? const Value.absent()
          : Value(pendingBody),
      updatedAt: Value(updatedAt),
    );
  }

  factory PosCartRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PosCartRow(
      organizationId: serializer.fromJson<String>(json['organizationId']),
      userId: serializer.fromJson<String>(json['userId']),
      cartJson: serializer.fromJson<String>(json['cartJson']),
      pendingKey: serializer.fromJson<String?>(json['pendingKey']),
      pendingBody: serializer.fromJson<String?>(json['pendingBody']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'organizationId': serializer.toJson<String>(organizationId),
      'userId': serializer.toJson<String>(userId),
      'cartJson': serializer.toJson<String>(cartJson),
      'pendingKey': serializer.toJson<String?>(pendingKey),
      'pendingBody': serializer.toJson<String?>(pendingBody),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  PosCartRow copyWith({
    String? organizationId,
    String? userId,
    String? cartJson,
    Value<String?> pendingKey = const Value.absent(),
    Value<String?> pendingBody = const Value.absent(),
    DateTime? updatedAt,
  }) => PosCartRow(
    organizationId: organizationId ?? this.organizationId,
    userId: userId ?? this.userId,
    cartJson: cartJson ?? this.cartJson,
    pendingKey: pendingKey.present ? pendingKey.value : this.pendingKey,
    pendingBody: pendingBody.present ? pendingBody.value : this.pendingBody,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  PosCartRow copyWithCompanion(PosCartsCompanion data) {
    return PosCartRow(
      organizationId: data.organizationId.present
          ? data.organizationId.value
          : this.organizationId,
      userId: data.userId.present ? data.userId.value : this.userId,
      cartJson: data.cartJson.present ? data.cartJson.value : this.cartJson,
      pendingKey: data.pendingKey.present
          ? data.pendingKey.value
          : this.pendingKey,
      pendingBody: data.pendingBody.present
          ? data.pendingBody.value
          : this.pendingBody,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PosCartRow(')
          ..write('organizationId: $organizationId, ')
          ..write('userId: $userId, ')
          ..write('cartJson: $cartJson, ')
          ..write('pendingKey: $pendingKey, ')
          ..write('pendingBody: $pendingBody, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    organizationId,
    userId,
    cartJson,
    pendingKey,
    pendingBody,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PosCartRow &&
          other.organizationId == this.organizationId &&
          other.userId == this.userId &&
          other.cartJson == this.cartJson &&
          other.pendingKey == this.pendingKey &&
          other.pendingBody == this.pendingBody &&
          other.updatedAt == this.updatedAt);
}

class PosCartsCompanion extends UpdateCompanion<PosCartRow> {
  final Value<String> organizationId;
  final Value<String> userId;
  final Value<String> cartJson;
  final Value<String?> pendingKey;
  final Value<String?> pendingBody;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const PosCartsCompanion({
    this.organizationId = const Value.absent(),
    this.userId = const Value.absent(),
    this.cartJson = const Value.absent(),
    this.pendingKey = const Value.absent(),
    this.pendingBody = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PosCartsCompanion.insert({
    required String organizationId,
    required String userId,
    required String cartJson,
    this.pendingKey = const Value.absent(),
    this.pendingBody = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : organizationId = Value(organizationId),
       userId = Value(userId),
       cartJson = Value(cartJson);
  static Insertable<PosCartRow> custom({
    Expression<String>? organizationId,
    Expression<String>? userId,
    Expression<String>? cartJson,
    Expression<String>? pendingKey,
    Expression<String>? pendingBody,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (organizationId != null) 'organization_id': organizationId,
      if (userId != null) 'user_id': userId,
      if (cartJson != null) 'cart_json': cartJson,
      if (pendingKey != null) 'pending_key': pendingKey,
      if (pendingBody != null) 'pending_body': pendingBody,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PosCartsCompanion copyWith({
    Value<String>? organizationId,
    Value<String>? userId,
    Value<String>? cartJson,
    Value<String?>? pendingKey,
    Value<String?>? pendingBody,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return PosCartsCompanion(
      organizationId: organizationId ?? this.organizationId,
      userId: userId ?? this.userId,
      cartJson: cartJson ?? this.cartJson,
      pendingKey: pendingKey ?? this.pendingKey,
      pendingBody: pendingBody ?? this.pendingBody,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (organizationId.present) {
      map['organization_id'] = Variable<String>(organizationId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (cartJson.present) {
      map['cart_json'] = Variable<String>(cartJson.value);
    }
    if (pendingKey.present) {
      map['pending_key'] = Variable<String>(pendingKey.value);
    }
    if (pendingBody.present) {
      map['pending_body'] = Variable<String>(pendingBody.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PosCartsCompanion(')
          ..write('organizationId: $organizationId, ')
          ..write('userId: $userId, ')
          ..write('cartJson: $cartJson, ')
          ..write('pendingKey: $pendingKey, ')
          ..write('pendingBody: $pendingBody, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DeviceConfigTable deviceConfig = $DeviceConfigTable(this);
  late final $PosCartsTable posCarts = $PosCartsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [deviceConfig, posCarts];
}

typedef $$DeviceConfigTableCreateCompanionBuilder =
    DeviceConfigCompanion Function({
      required String key,
      required String value,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });
typedef $$DeviceConfigTableUpdateCompanionBuilder =
    DeviceConfigCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$DeviceConfigTableFilterComposer
    extends Composer<_$AppDatabase, $DeviceConfigTable> {
  $$DeviceConfigTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DeviceConfigTableOrderingComposer
    extends Composer<_$AppDatabase, $DeviceConfigTable> {
  $$DeviceConfigTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DeviceConfigTableAnnotationComposer
    extends Composer<_$AppDatabase, $DeviceConfigTable> {
  $$DeviceConfigTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$DeviceConfigTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DeviceConfigTable,
          DeviceConfigEntry,
          $$DeviceConfigTableFilterComposer,
          $$DeviceConfigTableOrderingComposer,
          $$DeviceConfigTableAnnotationComposer,
          $$DeviceConfigTableCreateCompanionBuilder,
          $$DeviceConfigTableUpdateCompanionBuilder,
          (
            DeviceConfigEntry,
            BaseReferences<
              _$AppDatabase,
              $DeviceConfigTable,
              DeviceConfigEntry
            >,
          ),
          DeviceConfigEntry,
          PrefetchHooks Function()
        > {
  $$DeviceConfigTableTableManager(_$AppDatabase db, $DeviceConfigTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeviceConfigTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeviceConfigTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeviceConfigTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DeviceConfigCompanion(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DeviceConfigCompanion.insert(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DeviceConfigTable, DeviceConfigEntry>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DeviceConfigTable,
                    DeviceConfigEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DeviceConfigTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DeviceConfigTable,
      DeviceConfigEntry,
      $$DeviceConfigTableFilterComposer,
      $$DeviceConfigTableOrderingComposer,
      $$DeviceConfigTableAnnotationComposer,
      $$DeviceConfigTableCreateCompanionBuilder,
      $$DeviceConfigTableUpdateCompanionBuilder,
      (
        DeviceConfigEntry,
        BaseReferences<_$AppDatabase, $DeviceConfigTable, DeviceConfigEntry>,
      ),
      DeviceConfigEntry,
      PrefetchHooks Function()
    >;
typedef $$PosCartsTableCreateCompanionBuilder = PosCartsCompanion Function({
  required String organizationId,
  required String userId,
  required String cartJson,
  Value<String?> pendingKey,
  Value<String?> pendingBody,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});
typedef $$PosCartsTableUpdateCompanionBuilder = PosCartsCompanion Function({
  Value<String> organizationId,
  Value<String> userId,
  Value<String> cartJson,
  Value<String?> pendingKey,
  Value<String?> pendingBody,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

class $$PosCartsTableFilterComposer
    extends Composer<_$AppDatabase, $PosCartsTable> {
  $$PosCartsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get organizationId => $composableBuilder(
    column: $table.organizationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cartJson => $composableBuilder(
    column: $table.cartJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pendingKey => $composableBuilder(
    column: $table.pendingKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pendingBody => $composableBuilder(
    column: $table.pendingBody,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PosCartsTableOrderingComposer
    extends Composer<_$AppDatabase, $PosCartsTable> {
  $$PosCartsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get organizationId => $composableBuilder(
    column: $table.organizationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cartJson => $composableBuilder(
    column: $table.cartJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pendingKey => $composableBuilder(
    column: $table.pendingKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pendingBody => $composableBuilder(
    column: $table.pendingBody,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PosCartsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PosCartsTable> {
  $$PosCartsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get organizationId => $composableBuilder(
    column: $table.organizationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get cartJson =>
      $composableBuilder(column: $table.cartJson, builder: (column) => column);

  GeneratedColumn<String> get pendingKey => $composableBuilder(
    column: $table.pendingKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pendingBody => $composableBuilder(
    column: $table.pendingBody,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$PosCartsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PosCartsTable,
          PosCartRow,
          $$PosCartsTableFilterComposer,
          $$PosCartsTableOrderingComposer,
          $$PosCartsTableAnnotationComposer,
          $$PosCartsTableCreateCompanionBuilder,
          $$PosCartsTableUpdateCompanionBuilder,
          (
            PosCartRow,
            BaseReferences<_$AppDatabase, $PosCartsTable, PosCartRow>,
          ),
          PosCartRow,
          PrefetchHooks Function()
        > {
  $$PosCartsTableTableManager(_$AppDatabase db, $PosCartsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PosCartsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PosCartsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PosCartsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> organizationId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> cartJson = const Value.absent(),
                Value<String?> pendingKey = const Value.absent(),
                Value<String?> pendingBody = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PosCartsCompanion(
                organizationId: organizationId,
                userId: userId,
                cartJson: cartJson,
                pendingKey: pendingKey,
                pendingBody: pendingBody,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String organizationId,
                required String userId,
                required String cartJson,
                Value<String?> pendingKey = const Value.absent(),
                Value<String?> pendingBody = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PosCartsCompanion.insert(
                organizationId: organizationId,
                userId: userId,
                cartJson: cartJson,
                pendingKey: pendingKey,
                pendingBody: pendingBody,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PosCartsTable, PosCartRow>(table),
                  BaseReferences<_$AppDatabase, $PosCartsTable, PosCartRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PosCartsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PosCartsTable,
      PosCartRow,
      $$PosCartsTableFilterComposer,
      $$PosCartsTableOrderingComposer,
      $$PosCartsTableAnnotationComposer,
      $$PosCartsTableCreateCompanionBuilder,
      $$PosCartsTableUpdateCompanionBuilder,
      (PosCartRow, BaseReferences<_$AppDatabase, $PosCartsTable, PosCartRow>),
      PosCartRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DeviceConfigTableTableManager get deviceConfig =>
      $$DeviceConfigTableTableManager(_db, _db.deviceConfig);
  $$PosCartsTableTableManager get posCarts =>
      $$PosCartsTableTableManager(_db, _db.posCarts);
}
