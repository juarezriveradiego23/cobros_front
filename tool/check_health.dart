// Consulta el health check del backend desde la terminal (Linux o Windows).
//
//   dart run tool/check_health.dart [URL_BASE]
//
// URL_BASE por defecto: http://localhost:3000. Sale con código 0 si el
// backend responde "ok", 1 en cualquier otro caso.
import 'dart:io';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/health/data/health_api.dart';

Future<void> main(List<String> args) async {
  final baseUrl = args.isNotEmpty ? args.first : 'http://localhost:3000';
  final dio = createDio(baseUrl);
  try {
    final status = await HealthApi(dio).fetch();
    stdout
      ..writeln('API:      $baseUrl${HealthApi.path}')
      ..writeln('status:   ${status.overall.name}')
      ..writeln('database: ${status.database.name}')
      ..writeln('redis:    ${status.redis.name}');
    if (status.message != null) stdout.writeln('detalle:  ${status.message}');
    exitCode = status.isOk ? 0 : 1;
  } finally {
    dio.close(force: true);
  }
}
