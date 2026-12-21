import 'package:cobros_front/features/auth/domain/current_user.dart';

/// Cuerpo `Me` de la API.
Map<String, dynamic> meJson({
  String username = 'admin',
  bool mustChangePin = false,
  List<String> permissions = const ['users.read'],
}) => {
  'id': 'u-1',
  'username': username,
  'mustChangePin': mustChangePin,
  'organization': {'id': 'o-1', 'code': 'demo', 'name': 'Demo'},
  'branch': {'id': 'b-1', 'code': 'matriz', 'name': 'Matriz'},
  'employee': {
    'id': 'e-1',
    'employeeNumber': 'ADM-001',
    'firstName': 'Ana',
    'lastName': 'López',
  },
  'roles': [
    {'code': 'admin', 'name': 'Administrador'},
  ],
  'permissions': permissions,
};

/// Usuario de sesión para pruebas de widgets.
CurrentUser testUser({
  bool mustChangePin = false,
  Set<String> permissions = const {},
}) => CurrentUser(
  id: 'u-1',
  username: 'admin',
  mustChangePin: mustChangePin,
  organization: const OrganizationRef(id: 'o-1', code: 'demo', name: 'Demo'),
  branch: const BranchRef(id: 'b-1', code: 'matriz', name: 'Matriz'),
  employee: const EmployeeRef(
    id: 'e-1',
    employeeNumber: 'ADM-001',
    firstName: 'Ana',
    lastName: 'López',
  ),
  roles: const [RoleRef(code: 'admin', name: 'Administrador')],
  permissions: permissions,
);

/// Todos los permisos de usuarios.
const Set<String> allUserPermissions = {
  'users.read',
  'users.create',
  'users.update',
  'users.deactivate',
  'users.reset_pin',
  'roles.read',
  'branches.read',
};
