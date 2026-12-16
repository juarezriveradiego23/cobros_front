import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';

import '../../helpers/fake_http_client_adapter.dart';

const _okBody = {
  'status': 'ok',
  'info': {
    'database': {'status': 'up'},
    'redis': {'status': 'up'},
  },
  'error': <String, Object>{},
  'details': {
    'database': {'status': 'up'},
    'redis': {'status': 'up'},
  },
};

const _redisDownBody = {
  'status': 'error',
  'info': {
    'database': {'status': 'up'},
  },
  'error': {
    'redis': {'status': 'down', 'message': 'unreachable'},
  },
  'details': {
    'database': {'status': 'up'},
    'redis': {'status': 'down', 'message': 'unreachable'},
  },
};

HealthApi _api(FakeHttpClientAdapter adapter) {
  final dio = createDio('http://localhost:3000')..httpClientAdapter = adapter;
  return HealthApi(dio);
}

void main() {
  test('200: estado ok con database y redis arriba', () async {
    final adapter = FakeHttpClientAdapter(body: _okBody);

    final status = await _api(adapter).fetch();

    expect(adapter.requestedPaths, ['/api/v1/health']);
    expect(status.overall, ApiOverall.ok);
    expect(status.isOk, isTrue);
    expect(status.database, ComponentStatus.up);
    expect(status.redis, ComponentStatus.up);
    expect(status.message, isNull);
  });

  test('503: estado error con redis caído', () async {
    final adapter = FakeHttpClientAdapter(
      statusCode: 503,
      body: _redisDownBody,
    );

    final status = await _api(adapter).fetch();

    expect(status.overall, ApiOverall.error);
    expect(status.database, ComponentStatus.up);
    expect(status.redis, ComponentStatus.down);
    expect(status.message, 'redis: unreachable');
  });

  test('sin conexión: estado unreachable', () async {
    final adapter = FakeHttpClientAdapter(failConnection: true);

    final status = await _api(adapter).fetch();

    expect(status.overall, ApiOverall.unreachable);
    expect(status.database, ComponentStatus.unknown);
    expect(status.redis, ComponentStatus.unknown);
    expect(status.message, 'sin conexión con el servidor');
  });
}
