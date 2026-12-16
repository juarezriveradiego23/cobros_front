/// Estado general reportado por `GET /api/v1/health`.
enum ApiOverall { ok, error, unreachable }

/// Estado de un componente del backend (base de datos, redis).
enum ComponentStatus { up, down, unknown }

/// Resultado del health check del backend. Dart puro, sin Flutter.
class HealthStatus {
  const HealthStatus({
    required this.overall,
    required this.database,
    required this.redis,
    this.message,
  });

  /// Respuesta de @nestjs/terminus:
  /// `{"status":"ok|error","details":{"database":{"status":"up"},...}}`.
  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    final details = json['details'];
    final detailsMap = details is Map<String, dynamic>
        ? details
        : const <String, dynamic>{};

    final messages = <String>[
      for (final entry in detailsMap.entries)
        if (entry.value case {'status': 'down', 'message': final String msg})
          '${entry.key}: $msg',
    ];

    return HealthStatus(
      overall: json['status'] == 'ok' ? ApiOverall.ok : ApiOverall.error,
      database: _component(detailsMap['database']),
      redis: _component(detailsMap['redis']),
      message: messages.isEmpty ? null : messages.join(', '),
    );
  }

  /// El backend no respondió (sin red, timeout, servidor apagado).
  factory HealthStatus.unreachable(String reason) => HealthStatus(
    overall: ApiOverall.unreachable,
    database: ComponentStatus.unknown,
    redis: ComponentStatus.unknown,
    message: reason,
  );

  final ApiOverall overall;
  final ComponentStatus database;
  final ComponentStatus redis;

  /// Detalle corto del problema, si lo hay.
  final String? message;

  bool get isOk => overall == ApiOverall.ok;

  static ComponentStatus _component(Object? value) {
    return switch (value) {
      {'status': 'up'} => ComponentStatus.up,
      {'status': 'down'} => ComponentStatus.down,
      _ => ComponentStatus.unknown,
    };
  }

  @override
  String toString() =>
      'HealthStatus(overall: ${overall.name}, database: ${database.name}, '
      'redis: ${redis.name}${message == null ? '' : ', message: $message'})';
}
