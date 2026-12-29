/// Hora del dispositivo para `clientCreatedAt` (design §16.7 paso 1). Dart
/// puro.
library;

/// [now] en UTC truncada a milisegundos (`2026-12-28T19:00:53.584Z`): en Dart
/// nativo `DateTime.now()` trae microsegundos y la API solo admite 3
/// decimales (`INSTANT_PATTERN`).
String clientInstant(DateTime now) => DateTime.fromMillisecondsSinceEpoch(
  now.toUtc().millisecondsSinceEpoch,
  isUtc: true,
).toIso8601String();
