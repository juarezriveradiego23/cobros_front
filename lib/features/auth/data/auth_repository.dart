import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/data/account_api.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';
import 'package:cobros_front/features/auth/data/token_refresher.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';

/// Sesión del usuario: login, recuperación al arrancar, cambio de PIN y
/// cierre. Los errores de la API salen como [ApiError].
class AuthRepository {
  AuthRepository({
    required this._sessionApi,
    required this._accountApi,
    required this._refresher,
    required this._storage,
    required this._tokens,
    required this._clientKind,
  });

  final SessionApi _sessionApi;
  final AccountApi _accountApi;
  final TokenRefresher _refresher;
  final TokenStorage _storage;
  final AccessTokenHolder _tokens;
  final ClientKind _clientKind;

  Future<CurrentUser> login({
    required String organizationCode,
    required String username,
    required String pin,
  }) async {
    try {
      final result = await _sessionApi.login(
        organizationCode: organizationCode,
        username: username,
        pin: pin,
      );
      await _saveTokens(result.tokens);
      return result.user;
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// Recupera la sesión al arrancar. `null` si no hay sesión; [ApiError] con
  /// `isNetwork` si el servidor no respondió.
  Future<CurrentUser?> restore() async {
    if (!await _refresher.refresh()) return null;
    try {
      return await _accountApi.me();
    } on DioException catch (e) {
      final error = ApiError.fromDio(e);
      if (error.isNetwork) throw error;
      await clearLocal();
      return null;
    }
  }

  Future<CurrentUser> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    try {
      final result = await _accountApi.changePin(
        currentPin: currentPin,
        newPin: newPin,
      );
      await _saveTokens(result.tokens);
      return result.user;
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  /// Avisa a la API (revoca el refresh) y, aunque falle, borra la sesión local.
  Future<void> logout() async {
    try {
      final stored = _clientKind == ClientKind.native
          ? await _storage.readRefreshToken()
          : null;
      await _sessionApi.logout(stored);
    } on Object {
      // Sin red o error del servidor: la sesión local se borra igual.
    } finally {
      await clearLocal();
    }
  }

  /// Borra el access token y el refresh guardado.
  Future<void> clearLocal() async {
    _tokens.clear();
    await _storage.clearRefreshToken();
  }

  Future<void> _saveTokens(SessionTokens tokens) async {
    _tokens.token = tokens.accessToken;
    final refresh = tokens.refreshToken;
    if (_clientKind == ClientKind.native && refresh != null) {
      await _storage.writeRefreshToken(refresh);
    }
  }
}
