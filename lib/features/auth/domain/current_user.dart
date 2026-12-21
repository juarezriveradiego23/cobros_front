/// Usuario de la sesión (`GET /api/v1/auth/me` y `user` del login). Dart puro.
class CurrentUser {
  const CurrentUser({
    required this.id,
    required this.username,
    required this.mustChangePin,
    required this.organization,
    this.branch,
    this.employee,
    this.roles = const [],
    this.permissions = const {},
  });

  factory CurrentUser.fromJson(Map<String, dynamic> json) {
    final branch = json['branch'];
    final employee = json['employee'];
    return CurrentUser(
      id: json['id'] as String,
      username: json['username'] as String,
      mustChangePin: json['mustChangePin'] as bool,
      organization: OrganizationRef.fromJson(
        json['organization'] as Map<String, dynamic>,
      ),
      branch: branch is Map<String, dynamic>
          ? BranchRef.fromJson(branch)
          : null,
      employee: employee is Map<String, dynamic>
          ? EmployeeRef.fromJson(employee)
          : null,
      roles: [
        for (final r in json['roles'] as List<dynamic>)
          RoleRef.fromJson(r as Map<String, dynamic>),
      ],
      permissions: {
        for (final p in json['permissions'] as List<dynamic>) p as String,
      },
    );
  }

  final String id;
  final String username;
  final bool mustChangePin;
  final OrganizationRef organization;
  final BranchRef? branch;
  final EmployeeRef? employee;
  final List<RoleRef> roles;
  final Set<String> permissions;

  /// `true` si el usuario tiene el permiso (`<dominio>.<acción>`).
  bool can(String permission) => permissions.contains(permission);

  /// Nombre del empleado o, si no tiene, el usuario.
  String get displayName => employee?.fullName ?? username;

  CurrentUser copyWith({bool? mustChangePin}) => CurrentUser(
    id: id,
    username: username,
    mustChangePin: mustChangePin ?? this.mustChangePin,
    organization: organization,
    branch: branch,
    employee: employee,
    roles: roles,
    permissions: permissions,
  );
}

class OrganizationRef {
  const OrganizationRef({
    required this.id,
    required this.code,
    required this.name,
  });

  factory OrganizationRef.fromJson(Map<String, dynamic> json) =>
      OrganizationRef(
        id: json['id'] as String,
        code: json['code'] as String,
        name: json['name'] as String,
      );

  final String id;
  final String code;
  final String name;
}

class BranchRef {
  const BranchRef({required this.id, required this.code, required this.name});

  factory BranchRef.fromJson(Map<String, dynamic> json) => BranchRef(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
  );

  final String id;
  final String code;
  final String name;
}

class EmployeeRef {
  const EmployeeRef({
    required this.id,
    required this.employeeNumber,
    required this.firstName,
    required this.lastName,
  });

  factory EmployeeRef.fromJson(Map<String, dynamic> json) => EmployeeRef(
    id: json['id'] as String,
    employeeNumber: json['employeeNumber'] as String,
    firstName: json['firstName'] as String,
    lastName: json['lastName'] as String,
  );

  final String id;
  final String employeeNumber;
  final String firstName;
  final String lastName;

  String get fullName => '$firstName $lastName';
}

class RoleRef {
  const RoleRef({required this.code, required this.name});

  factory RoleRef.fromJson(Map<String, dynamic> json) =>
      RoleRef(code: json['code'] as String, name: json['name'] as String);

  final String code;
  final String name;
}
