import 'package:dio/dio.dart';

import 'package:cobros_front/features/auth/domain/current_user.dart';

/// `TokenResponse` de la API. [refreshToken] solo viene en clientes nativos.
class SessionTokens {
  const SessionTokens({required this.accessToken, this.refreshToken});

  factory SessionTokens.fromJson(Map<String, dynamic> json) => SessionTokens(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String?,
  );

  final String accessToken;
  final String? refreshToken;
}

/// `LoginResponse` de la API (login y change-pin).
class LoginResult {
  const LoginResult({required this.tokens, required this.user});

  factory LoginResult.fromJson(Map<String, dynamic> json) => LoginResult(
    tokens: SessionTokens.fromJson(json),
    user: CurrentUser.fromJson(json['user'] as Map<String, dynamic>),
  );

  final SessionTokens tokens;
  final CurrentUser user;
}

/// Login, refresh y logout. Usa el Dio sin interceptor de auth (en web ya
/// lleva `X-Cobros-Client: web`), así que no puede entrar en bucle.
class SessionApi {
  SessionApi(this._dio);

  static const String loginPath = '/api/v1/auth/login';
  static const String refreshPath = '/api/v1/auth/refresh';
  static const String logoutPath = '/api/v1/auth/logout';

  final Dio _dio;

  Future<LoginResult> login({
    required String organizationCode,
    required String username,
    required String pin,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      loginPath,
      data: {
        'organizationCode': organizationCode,
        'username': username,
        'pin': pin,
      },
    );
    return LoginResult.fromJson(response.data!);
  }

  /// Nativo manda [refreshToken] en el cuerpo; web lo deja en `null` y el
  /// navegador manda la cookie.
  Future<SessionTokens> refresh(String? refreshToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      refreshPath,
      data: refreshToken == null ? null : {'refreshToken': refreshToken},
    );
    return SessionTokens.fromJson(response.data!);
  }

  /// Siempre responde 204, aunque el token no exista.
  Future<void> logout(String? refreshToken) async {
    await _dio.post<void>(
      logoutPath,
      data: refreshToken == null ? null : {'refreshToken': refreshToken},
    );
  }
}
