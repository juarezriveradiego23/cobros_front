import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/users/data/users_api.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';

final usersApiProvider = Provider<UsersApi>(
  (ref) => UsersApi(ref.watch(dioProvider)),
);

/// Roles de la organización para el formulario de alta y edición.
final rolesProvider = FutureProvider.autoDispose<List<RoleInfo>>(
  (ref) => ref.watch(usersApiProvider).roles(),
);

/// Sucursales activas para el formulario de alta y edición.
final branchesProvider = FutureProvider.autoDispose<List<BranchInfo>>(
  (ref) => ref.watch(usersApiProvider).branches(),
);

final userDetailProvider = FutureProvider.autoDispose
    .family<UserDetail, String>(
      (ref, id) => ref.watch(usersApiProvider).get(id),
    );
