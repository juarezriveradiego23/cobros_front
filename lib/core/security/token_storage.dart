import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dónde vive el refresh token entre arranques de la app.
abstract interface class TokenStorage {
  Future<String?> readRefreshToken();
  Future<void> writeRefreshToken(String token);
  Future<void> clearRefreshToken();
}

/// Nativo: flutter_secure_storage (Keychain, Keystore, libsecret, DPAPI).
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage(this._storage);

  static const String refreshTokenKey = 'auth.refresh_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readRefreshToken() => _storage.read(key: refreshTokenKey);

  @override
  Future<void> writeRefreshToken(String token) =>
      _storage.write(key: refreshTokenKey, value: token);

  @override
  Future<void> clearRefreshToken() => _storage.delete(key: refreshTokenKey);
}

/// Web: el refresh vive en una cookie HttpOnly que Dart nunca toca.
class NoopTokenStorage implements TokenStorage {
  const NoopTokenStorage();

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String token) async {}

  @override
  Future<void> clearRefreshToken() async {}
}

/// Pruebas: guarda el refresh en memoria.
class InMemoryTokenStorage implements TokenStorage {
  InMemoryTokenStorage([this.refreshToken]);

  String? refreshToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> writeRefreshToken(String token) async => refreshToken = token;

  @override
  Future<void> clearRefreshToken() async => refreshToken = null;
}
