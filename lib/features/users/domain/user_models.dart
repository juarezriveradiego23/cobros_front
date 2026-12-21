/// Modelos de la administración de usuarios (`/api/v1/users`, `/roles`,
/// `/branches`). Dart puro.
library;

enum UserStatus { active, inactive }

class UserBranch {
  const UserBranch({required this.id, required this.name});

  factory UserBranch.fromJson(Map<String, dynamic> json) =>
      UserBranch(id: json['id'] as String, name: json['name'] as String);

  final String id;
  final String name;
}

class UserRole {
  const UserRole({required this.id, required this.code, required this.name});

  factory UserRole.fromJson(Map<String, dynamic> json) => UserRole(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
  );

  final String id;
  final String code;
  final String name;
}

/// Fila de `GET /users`.
class UserSummary {
  const UserSummary({
    required this.id,
    required this.username,
    required this.status,
    required this.mustChangePin,
    this.firstName,
    this.lastName,
    this.employeeNumber,
    this.branch,
    this.roles = const [],
    this.lockedUntil,
    this.lastLoginAt,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) {
    final branch = json['branch'];
    return UserSummary(
      id: json['id'] as String,
      username: json['username'] as String,
      status: json['status'] == 'inactive'
          ? UserStatus.inactive
          : UserStatus.active,
      mustChangePin: json['mustChangePin'] as bool,
      firstName: json['firstName'] as String?,
      lastName: json['lastName'] as String?,
      employeeNumber: json['employeeNumber'] as String?,
      branch: branch is Map<String, dynamic>
          ? UserBranch.fromJson(branch)
          : null,
      roles: [
        for (final r in json['roles'] as List<dynamic>)
          UserRole.fromJson(r as Map<String, dynamic>),
      ],
      lockedUntil: _date(json['lockedUntil']),
      lastLoginAt: _date(json['lastLoginAt']),
    );
  }

  final String id;
  final String username;
  final UserStatus status;
  final bool mustChangePin;
  final String? firstName;
  final String? lastName;
  final String? employeeNumber;
  final UserBranch? branch;
  final List<UserRole> roles;

  /// `null` si no está bloqueado o el bloqueo ya venció.
  final DateTime? lockedUntil;
  final DateTime? lastLoginAt;

  bool get isActive => status == UserStatus.active;

  bool get isLocked =>
      lockedUntil != null && lockedUntil!.isAfter(DateTime.now());

  /// Nombre y apellidos o, si no tiene empleado, el usuario.
  String get displayName => firstName == null && lastName == null
      ? username
      : [firstName, lastName].whereType<String>().join(' ');
}

/// `GET /users/:id` y respuesta de alta, edición, baja y reactivación.
class UserDetail extends UserSummary {
  const UserDetail({
    required super.id,
    required super.username,
    required super.status,
    required super.mustChangePin,
    super.firstName,
    super.lastName,
    super.employeeNumber,
    super.branch,
    super.roles,
    super.lockedUntil,
    super.lastLoginAt,
    required this.createdAt,
    required this.updatedAt,
    this.deactivatedAt,
  });

  factory UserDetail.fromJson(Map<String, dynamic> json) {
    final s = UserSummary.fromJson(json);
    return UserDetail(
      id: s.id,
      username: s.username,
      status: s.status,
      mustChangePin: s.mustChangePin,
      firstName: s.firstName,
      lastName: s.lastName,
      employeeNumber: s.employeeNumber,
      branch: s.branch,
      roles: s.roles,
      lockedUntil: s.lockedUntil,
      lastLoginAt: s.lastLoginAt,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      deactivatedAt: _date(json['deactivatedAt']),
    );
  }

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deactivatedAt;
}

/// `GET /roles`.
class RoleInfo {
  const RoleInfo({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.isSystem = false,
    this.permissions = const [],
  });

  factory RoleInfo.fromJson(Map<String, dynamic> json) => RoleInfo(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    description: json['description'] as String?,
    isSystem: json['isSystem'] as bool? ?? false,
    permissions: [
      for (final p in json['permissions'] as List<dynamic>? ?? const [])
        p as String,
    ],
  );

  final String id;
  final String code;
  final String name;
  final String? description;
  final bool isSystem;
  final List<String> permissions;
}

/// `GET /branches` (solo activas).
class BranchInfo {
  const BranchInfo({required this.id, required this.code, required this.name});

  factory BranchInfo.fromJson(Map<String, dynamic> json) => BranchInfo(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
  );

  final String id;
  final String code;
  final String name;
}

/// Página de resultados (`{ items, total, page, pageSize }`).
class PagedResult<T> {
  const PagedResult({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<T> items;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => page * pageSize < total;
}

/// Datos de alta (`POST /users`).
class NewUser {
  const NewUser({
    required this.username,
    required this.temporaryPin,
    required this.firstName,
    required this.lastName,
    required this.employeeNumber,
    required this.branchId,
    required this.roleIds,
  });

  final String username;
  final String temporaryPin;
  final String firstName;
  final String lastName;
  final String employeeNumber;
  final String branchId;
  final List<String> roleIds;

  Map<String, dynamic> toJson() => {
    'username': username,
    'temporaryPin': temporaryPin,
    'firstName': firstName,
    'lastName': lastName,
    'employeeNumber': employeeNumber,
    'branchId': branchId,
    'roleIds': roleIds,
  };
}

/// Cambios de `PATCH /users/:id`: solo los campos que no son `null`.
class UserChanges {
  const UserChanges({
    this.firstName,
    this.lastName,
    this.employeeNumber,
    this.branchId,
    this.roleIds,
  });

  final String? firstName;
  final String? lastName;
  final String? employeeNumber;
  final String? branchId;
  final List<String>? roleIds;

  bool get isEmpty => toJson().isEmpty;

  Map<String, dynamic> toJson() => {
    'firstName': ?firstName,
    'lastName': ?lastName,
    'employeeNumber': ?employeeNumber,
    'branchId': ?branchId,
    'roleIds': ?roleIds,
  };
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;
