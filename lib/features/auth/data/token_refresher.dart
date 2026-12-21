import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';

/// Renueva el access token con el refresh guardado (nativo) o con la cookie
/// (web).
class TokenRefresher {
  TokenRefresher({
    required this._api,
    required this._storage,
    required this._tokens,
    required this._clientKind,
  });

  final SessionApi _api;
  final TokenStorage _storage;
  final AccessTokenHolder _tokens;
  final ClientKind _clientKind;

  /// `true` si hay un access token nuevo; `false` si no hay sesión o la API la
  /// rechazó (en ese caso borra el refresh guardado). Sin respuesta del
  /// servidor lanza [ApiError] y conserva el refresh para reintentar.
  Future<bool> refresh() async {
    String? stored;
    if (_clientKind == ClientKind.native) {
      stored = await _storage.readRefreshToken();
      if (stored == null) return false;
    }
    try {
      final tokens = await _api.refresh(stored);
      _tokens.token = tokens.accessToken;
      final rotated = tokens.refreshToken;
      if (_clientKind == ClientKind.native && rotated != null) {
        await _storage.writeRefreshToken(rotated);
      }
      return true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        _tokens.clear();
        await _storage.clearRefreshToken();
        return false;
      }
      throw ApiError.fromDio(e);
    }
  }
}
