import 'package:dio/dio.dart';

import 'package:cobros_front/features/health/domain/health_status.dart';

/// Cliente del health check del backend. Dart puro, sin Flutter.
class HealthApi {
  HealthApi(this._dio);

  static const String path = '/api/v1/health';

  final Dio _dio;

  Future<HealthStatus> fetch() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(path);
      final data = response.data;
      if (data == null) return HealthStatus.unreachable('respuesta vacía');
      return HealthStatus.fromJson(data);
    } on DioException catch (e) {
      // 503: terminus responde con el mismo formato y el componente caído.
      final body = e.response?.data;
      if (body is Map<String, dynamic>) return HealthStatus.fromJson(body);
      return HealthStatus.unreachable(_reason(e));
    }
  }

  static String _reason(DioException e) {
    final code = e.response?.statusCode;
    if (code != null) return 'HTTP $code';
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => 'tiempo de espera agotado',
      DioExceptionType.connectionError => 'sin conexión con el servidor',
      _ => e.type.name,
    };
  }
}
