import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/users/domain/user_models.dart';

/// Usuarios, roles y sucursales. Usa el Dio con `AuthInterceptor`; los
/// errores salen como [ApiError].
class UsersApi {
  UsersApi(this._dio);

  static const String usersPath = '/api/v1/users';
  static const String rolesPath = '/api/v1/roles';
  static const String branchesPath = '/api/v1/branches';

  final Dio _dio;

  Future<PagedResult<UserSummary>> list({
    UserStatus? status,
    String? search,
    int page = 1,
    int pageSize = 20,
  }) => _call(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      usersPath,
      queryParameters: {
        'status': ?status?.name,
        if (search != null && search.isNotEmpty) 'search': search,
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = response.data!;
    return PagedResult(
      items: [
        for (final item in data['items'] as List<dynamic>)
          UserSummary.fromJson(item as Map<String, dynamic>),
      ],
      total: data['total'] as int,
      page: data['page'] as int,
      pageSize: data['pageSize'] as int,
    );
  });

  Future<UserDetail> get(String id) =>
      _detail(() => _dio.get('$usersPath/$id'));

  Future<UserDetail> create(NewUser user) =>
      _detail(() => _dio.post(usersPath, data: user.toJson()));

  Future<UserDetail> update(String id, UserChanges changes) =>
      _detail(() => _dio.patch('$usersPath/$id', data: changes.toJson()));

  Future<UserDetail> deactivate(String id) =>
      _detail(() => _dio.post('$usersPath/$id/deactivate'));

  Future<UserDetail> reactivate(String id) =>
      _detail(() => _dio.post('$usersPath/$id/reactivate'));

  /// 204 sin cuerpo; el usuario deberá cambiar el PIN al entrar.
  Future<void> resetPin(String id, String temporaryPin) => _call(
    () => _dio.post<void>(
      '$usersPath/$id/reset-pin',
      data: {'temporaryPin': temporaryPin},
    ),
  );

  Future<List<RoleInfo>> roles() => _call(() async {
    final response = await _dio.get<List<dynamic>>(rolesPath);
    return [
      for (final r in response.data!)
        RoleInfo.fromJson(r as Map<String, dynamic>),
    ];
  });

  Future<List<BranchInfo>> branches() => _call(() async {
    final response = await _dio.get<List<dynamic>>(branchesPath);
    return [
      for (final b in response.data!)
        BranchInfo.fromJson(b as Map<String, dynamic>),
    ];
  });

  Future<UserDetail> _detail(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => _call(() async => UserDetail.fromJson((await request()).data!));

  static Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}
