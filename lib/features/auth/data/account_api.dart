import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';

/// Endpoints de la cuenta que necesitan access token. Usa el Dio con
/// `AuthInterceptor`.
class AccountApi {
  AccountApi(this._dio, this._clientKind);

  static const String mePath = '/api/v1/auth/me';
  static const String changePinPath = '/api/v1/auth/change-pin';

  final Dio _dio;
  final ClientKind _clientKind;

  Future<CurrentUser> me() async {
    final response = await _dio.get<Map<String, dynamic>>(mePath);
    return CurrentUser.fromJson(response.data!);
  }

  /// Devuelve tokens nuevos; en web la API pone una cookie nueva.
  Future<LoginResult> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      changePinPath,
      data: {'currentPin': currentPin, 'newPin': newPin},
      options: _clientKind == ClientKind.web
          ? Options(headers: {clientHeader: webClientValue})
          : null,
    );
    return LoginResult.fromJson(response.data!);
  }
}
