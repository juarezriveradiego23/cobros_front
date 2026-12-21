import 'package:cobros_front/features/users/data/users_api.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';

UserDetail sampleUser({
  String id = 'u-2',
  String username = 'caja1',
  UserStatus status = UserStatus.active,
  bool mustChangePin = false,
  DateTime? lockedUntil,
}) => UserDetail(
  id: id,
  username: username,
  status: status,
  mustChangePin: mustChangePin,
  firstName: 'Luis',
  lastName: 'Pérez',
  employeeNumber: 'CAJ-001',
  branch: const UserBranch(id: 'b-1', name: 'Matriz'),
  roles: const [UserRole(id: 'r-cashier', code: 'cashier', name: 'Cajero')],
  lockedUntil: lockedUntil,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// API de usuarios en memoria.
class FakeUsersApi implements UsersApi {
  FakeUsersApi({List<UserDetail>? users, this.pageSize = 20})
    : users = users ?? [sampleUser()];

  final List<UserDetail> users;
  final int pageSize;

  /// Si no es `null`, las acciones (alta, edición, baja, reset) lo lanzan.
  Object? actionError;

  final List<int> listedPages = [];
  final List<String> deactivated = [];
  final List<String> reactivated = [];
  final List<(String, String)> resetPins = [];
  final List<NewUser> created = [];

  @override
  Future<PagedResult<UserSummary>> list({
    UserStatus? status,
    String? search,
    int page = 1,
    int pageSize = 20,
  }) async {
    listedPages.add(page);
    final start = (page - 1) * this.pageSize;
    return PagedResult(
      items: users.skip(start).take(this.pageSize).toList(),
      total: users.length,
      page: page,
      pageSize: this.pageSize,
    );
  }

  @override
  Future<UserDetail> get(String id) async =>
      users.firstWhere((u) => u.id == id);

  @override
  Future<UserDetail> create(NewUser user) async {
    _fail();
    created.add(user);
    return sampleUser(username: user.username, mustChangePin: true);
  }

  @override
  Future<UserDetail> update(String id, UserChanges changes) async {
    _fail();
    return get(id);
  }

  @override
  Future<UserDetail> deactivate(String id) async {
    _fail();
    deactivated.add(id);
    return get(id);
  }

  @override
  Future<UserDetail> reactivate(String id) async {
    _fail();
    reactivated.add(id);
    return get(id);
  }

  @override
  Future<void> resetPin(String id, String temporaryPin) async {
    _fail();
    resetPins.add((id, temporaryPin));
  }

  @override
  Future<List<RoleInfo>> roles() async => const [
    RoleInfo(id: 'r-admin', code: 'admin', name: 'Administrador'),
    RoleInfo(id: 'r-cashier', code: 'cashier', name: 'Cajero'),
  ];

  @override
  Future<List<BranchInfo>> branches() async => const [
    BranchInfo(id: 'b-1', code: 'matriz', name: 'Matriz'),
  ];

  void _fail() {
    final error = actionError;
    if (error != null) throw error;
  }
}
