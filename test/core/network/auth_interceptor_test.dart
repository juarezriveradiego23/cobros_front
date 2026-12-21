import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/auth_interceptor.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';

import '../../helpers/routing_http_adapter.dart';

const _refreshPath = '/api/v1/auth/refresh';
const _dataPath = '/api/v1/data';

class _Harness {
  _Harness({required bool refreshSucceeds, bool dataAcceptsNew = true}) {
    holder.token = 'viejo';
    adapter.on(
      'POST',
      _refreshPath,
      (_) => refreshSucceeds
          ? const FakeResponse(200, {
              'accessToken': 'nuevo',
              'tokenType': 'Bearer',
              'expiresIn': 900,
            }, Duration(milliseconds: 30))
          : const FakeResponse(401, {
              'statusCode': 401,
              'message': 'Unauthorized',
              'errorCode': 'invalid_refresh_token',
            }, Duration(milliseconds: 30)),
    );
    adapter.on(
      'GET',
      _dataPath,
      (options) =>
          dataAcceptsNew && options.headers['Authorization'] == 'Bearer nuevo'
          ? const FakeResponse(200, {'ok': true})
          : const FakeResponse(401, {'statusCode': 401, 'message': 'no'}),
    );
    // Refresh por un Dio aparte, sin interceptor (como authDioProvider).
    final authDio = createDio('http://api.test')..httpClientAdapter = adapter;
    final coordinator = RefreshCoordinator(
      refresh: () async {
        try {
          final res = await authDio.post<Map<String, dynamic>>(_refreshPath);
          holder.token = res.data!['accessToken'] as String;
          return true;
        } on DioException {
          return false;
        }
      },
      onSessionExpired: () => sessionExpiredCalls++,
    );
    dio = createDio('http://api.test')..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(dio, tokens: holder, coordinator: coordinator),
    );
  }

  final adapter = RoutingHttpAdapter();
  final holder = AccessTokenHolder();
  late final Dio dio;
  int sessionExpiredCalls = 0;
}

void main() {
  test(
    'AC 15: 3 peticiones simultáneas con 401 hacen 1 refresh y 3 reintentos',
    () async {
      final h = _Harness(refreshSucceeds: true);

      final results = await Future.wait([
        for (var i = 0; i < 3; i++) h.dio.get<Map<String, dynamic>>(_dataPath),
      ]);

      expect(results.map((r) => r.statusCode), [200, 200, 200]);
      expect(h.adapter.count('POST', _refreshPath), 1);
      // 3 originales con el token viejo + 3 reintentos con el nuevo.
      expect(h.adapter.count('GET', _dataPath), 6);
      final auths = h.adapter.requests
          .where((r) => r.uri.path == _dataPath)
          .map((r) => r.headers['Authorization'])
          .toList();
      expect(auths.where((a) => a == 'Bearer viejo'), hasLength(3));
      expect(auths.where((a) => a == 'Bearer nuevo'), hasLength(3));
      expect(h.sessionExpiredCalls, 0);
    },
  );

  test('refresh fallido: cierra la sesión una sola vez y sin bucle', () async {
    final h = _Harness(refreshSucceeds: false);

    final outcomes = await Future.wait([
      for (var i = 0; i < 3; i++)
        h.dio
            .get<Object>(_dataPath)
            .then<Object?>((_) => null, onError: (Object e) => e),
    ]);

    for (final e in outcomes) {
      expect(e, isA<DioException>());
      expect((e as DioException).response?.statusCode, 401);
    }
    expect(h.adapter.count('POST', _refreshPath), 1);
    expect(h.adapter.count('GET', _dataPath), 3);
    expect(h.sessionExpiredCalls, 1);
  });

  test('un reintento con 401 se propaga sin renovar otra vez', () async {
    final h = _Harness(refreshSucceeds: true, dataAcceptsNew: false);

    await expectLater(
      h.dio.get<Object>(_dataPath),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(h.adapter.count('POST', _refreshPath), 1);
    expect(h.adapter.count('GET', _dataPath), 2);
    expect(h.sessionExpiredCalls, 0);
  });

  test('las rutas de sesión no se interceptan', () async {
    final h = _Harness(refreshSucceeds: true);
    for (final path in AuthInterceptor.skippedPaths) {
      h.adapter.on('POST', path, (_) => const FakeResponse(401, {}));
    }

    for (final path in AuthInterceptor.skippedPaths) {
      await expectLater(h.dio.post<Object>(path), throwsA(isA<DioException>()));
      expect(h.adapter.last('POST', path).headers['Authorization'], isNull);
    }
    // Solo las 3 llamadas directas; ninguna renovación adicional.
    expect(h.adapter.count('POST', _refreshPath), 1);
    expect(h.adapter.requests, hasLength(3));
    expect(h.sessionExpiredCalls, 0);
  });

  test('los errores que no son 401 se propagan sin renovar', () async {
    final h = _Harness(refreshSucceeds: true);
    h.adapter.on(
      'GET',
      _dataPath,
      (_) => const FakeResponse(403, {'errorCode': 'permission_denied'}),
    );

    await expectLater(
      h.dio.get<Object>(_dataPath),
      throwsA(isA<DioException>()),
    );
    expect(h.adapter.count('POST', _refreshPath), 0);
  });
}
