import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/data/account_api.dart';
import 'package:cobros_front/features/auth/data/auth_repository.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';
import 'package:cobros_front/features/auth/data/token_refresher.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/routing_http_adapter.dart';

const _base = 'http://api.test';
const _rtViejo = 'rt-viejo-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const _rtNuevo = 'rt-nuevo-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';

class _Setup {
  _Setup(this.clientKind, {String? storedRefresh}) {
    storage.refreshToken = storedRefresh;
    final authDio = createAuthDio(_base, clientKind)
      ..httpClientAdapter = adapter;
    final dio = createDio(_base)..httpClientAdapter = adapter;
    final sessionApi = SessionApi(authDio);
    repository = AuthRepository(
      sessionApi: sessionApi,
      accountApi: AccountApi(dio, clientKind),
      refresher: TokenRefresher(
        api: sessionApi,
        storage: storage,
        tokens: tokens,
        clientKind: clientKind,
      ),
      storage: storage,
      tokens: tokens,
      clientKind: clientKind,
    );
  }

  final ClientKind clientKind;
  final adapter = RoutingHttpAdapter();
  final storage = InMemoryTokenStorage();
  final tokens = AccessTokenHolder();
  late final AuthRepository repository;
}

Map<String, dynamic> _loginBody({String? refreshToken}) => {
  'accessToken': 'access-1',
  'tokenType': 'Bearer',
  'expiresIn': 900,
  'refreshToken': ?refreshToken,
  'user': meJson(),
};

void main() {
  test('login nativo guarda el refresh y deja el access en memoria', () async {
    final s = _Setup(ClientKind.native);
    s.adapter.on(
      'POST',
      SessionApi.loginPath,
      (_) => FakeResponse(200, _loginBody(refreshToken: _rtNuevo)),
    );

    final user = await s.repository.login(
      organizationCode: 'demo',
      username: 'admin',
      pin: '246810',
    );

    expect(user.username, 'admin');
    expect(user.can('users.read'), isTrue);
    expect(s.tokens.token, 'access-1');
    expect(s.storage.refreshToken, _rtNuevo);
    final request = s.adapter.last('POST', SessionApi.loginPath);
    expect(request.headers[clientHeader], isNull);
    expect(request.data, {
      'organizationCode': 'demo',
      'username': 'admin',
      'pin': '246810',
    });
  });

  test('login web manda X-Cobros-Client y no guarda nada', () async {
    final s = _Setup(ClientKind.web);
    s.adapter.on(
      'POST',
      SessionApi.loginPath,
      (_) => FakeResponse(200, _loginBody()),
    );

    await s.repository.login(
      organizationCode: 'demo',
      username: 'admin',
      pin: '246810',
    );

    expect(
      s.adapter.last('POST', SessionApi.loginPath).headers[clientHeader],
      webClientValue,
    );
    expect(s.tokens.token, 'access-1');
    expect(s.storage.refreshToken, isNull);
  });

  test('login con 401 devuelve ApiError invalid_credentials', () async {
    final s = _Setup(ClientKind.native);
    s.adapter.on(
      'POST',
      SessionApi.loginPath,
      (_) => const FakeResponse(401, {
        'statusCode': 401,
        'message': 'Usuario o PIN incorrectos.',
        'errorCode': 'invalid_credentials',
      }),
    );

    await expectLater(
      s.repository.login(organizationCode: 'demo', username: 'x', pin: '1'),
      throwsA(
        isA<ApiError>().having(
          (e) => e.errorCode,
          'errorCode',
          'invalid_credentials',
        ),
      ),
    );
    expect(s.storage.refreshToken, isNull);
    expect(s.tokens.token, isNull);
  });

  test('restore nativo sin token no llama a la red', () async {
    final s = _Setup(ClientKind.native);

    expect(await s.repository.restore(), isNull);
    expect(s.adapter.requests, isEmpty);
  });

  test('restore nativo renueva, rota el refresh y carga el usuario', () async {
    final s = _Setup(ClientKind.native, storedRefresh: _rtViejo);
    s.adapter.on(
      'POST',
      SessionApi.refreshPath,
      (_) => const FakeResponse(200, {
        'accessToken': 'access-2',
        'tokenType': 'Bearer',
        'expiresIn': 900,
        'refreshToken': _rtNuevo,
      }),
    );
    s.adapter.on('GET', AccountApi.mePath, (_) => FakeResponse(200, meJson()));

    final user = await s.repository.restore();

    expect(user?.username, 'admin');
    expect(s.adapter.last('POST', SessionApi.refreshPath).data, {
      'refreshToken': _rtViejo,
    });
    expect(s.storage.refreshToken, _rtNuevo);
    expect(s.tokens.token, 'access-2');
  });

  test('restore web usa la cookie: sin cuerpo y con la cabecera', () async {
    final s = _Setup(ClientKind.web);
    s.adapter.on(
      'POST',
      SessionApi.refreshPath,
      (_) => const FakeResponse(200, {
        'accessToken': 'access-2',
        'tokenType': 'Bearer',
        'expiresIn': 900,
      }),
    );
    s.adapter.on('GET', AccountApi.mePath, (_) => FakeResponse(200, meJson()));

    expect(await s.repository.restore(), isNotNull);
    final request = s.adapter.last('POST', SessionApi.refreshPath);
    expect(request.data, isNull);
    expect(request.headers[clientHeader], webClientValue);
    expect(s.storage.refreshToken, isNull);
  });

  test('un 401 en refresh limpia el almacenamiento', () async {
    final s = _Setup(ClientKind.native, storedRefresh: _rtViejo);
    s.adapter.on(
      'POST',
      SessionApi.refreshPath,
      (_) => const FakeResponse(401, {
        'statusCode': 401,
        'message': 'Sesión no válida',
        'errorCode': 'invalid_refresh_token',
      }),
    );

    expect(await s.repository.restore(), isNull);
    expect(s.storage.refreshToken, isNull);
    expect(s.tokens.token, isNull);
  });

  test('un error de red en refresh no borra el refresh guardado', () async {
    final s = _Setup(ClientKind.native, storedRefresh: _rtViejo);
    s.adapter.on(
      'POST',
      SessionApi.refreshPath,
      (_) => const FakeResponse.networkError(),
    );

    await expectLater(
      s.repository.restore(),
      throwsA(isA<ApiError>().having((e) => e.isNetwork, 'isNetwork', true)),
    );
    expect(s.storage.refreshToken, _rtViejo);
  });

  test('logout manda el refresh y borra la sesión aunque falle', () async {
    final s = _Setup(ClientKind.native, storedRefresh: _rtViejo);
    s.tokens.token = 'access-1';
    s.adapter.on(
      'POST',
      SessionApi.logoutPath,
      (_) => const FakeResponse.networkError(),
    );

    await s.repository.logout();

    expect(s.adapter.last('POST', SessionApi.logoutPath).data, {
      'refreshToken': _rtViejo,
    });
    expect(s.storage.refreshToken, isNull);
    expect(s.tokens.token, isNull);
  });

  test('change-pin web manda la cabecera y guarda el access nuevo', () async {
    final s = _Setup(ClientKind.web);
    s.adapter.on(
      'POST',
      AccountApi.changePinPath,
      (_) => FakeResponse(200, _loginBody()),
    );

    final user = await s.repository.changePin(
      currentPin: '246810',
      newPin: '135790',
    );

    expect(user.mustChangePin, isFalse);
    final request = s.adapter.last('POST', AccountApi.changePinPath);
    expect(request.headers[clientHeader], webClientValue);
    expect(request.data, {'currentPin': '246810', 'newPin': '135790'});
    expect(s.tokens.token, 'access-1');
  });
}
