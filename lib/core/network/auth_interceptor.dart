import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';

/// Renovación única de la sesión: todas las peticiones que fallan con 401 al
/// mismo tiempo esperan el mismo refresh. Dart puro, sin Riverpod.
class RefreshCoordinator {
  RefreshCoordinator({required this._refresh, required this._onSessionExpired});

  final Future<bool> Function() _refresh;
  final void Function() _onSessionExpired;
  Future<bool>? _inFlight;

  /// `true` si hay un access token nuevo. Si la API rechazó la renovación,
  /// avisa a `onSessionExpired` una sola vez, aunque la esperen varias
  /// peticiones. Si no se pudo renovar (sin red, 5xx, 429) lanza la
  /// [ApiError] sin cerrar la sesión, así el refresh guardado sigue sirviendo.
  Future<bool> refresh() =>
      _inFlight ??= _run().whenComplete(() => _inFlight = null);

  Future<bool> _run() async {
    bool refreshed;
    try {
      refreshed = await _refresh();
    } on ApiError {
      rethrow;
    } catch (_) {
      refreshed = false;
    }
    if (!refreshed) _onSessionExpired();
    return refreshed;
  }
}

/// Pone el access token en cada petición y, ante un 401, renueva una sola vez
/// y reintenta. Un reintento que vuelve a dar 401 se propaga sin renovar otra
/// vez, así que no hay bucles.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(
    this._dio, {
    required this._tokens,
    required this._coordinator,
  });

  /// Marca de la petición que ya se reintentó tras renovar.
  static const String retriedKey = 'authRetried';

  /// Rutas de sesión: no llevan Bearer ni se renuevan.
  static const Set<String> skippedPaths = {
    '/api/v1/auth/login',
    '/api/v1/auth/refresh',
    '/api/v1/auth/logout',
  };

  final Dio _dio;
  final AccessTokenHolder _tokens;
  final RefreshCoordinator _coordinator;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _tokens.token;
    if (token != null && !_isSkipped(options)) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        options.extra[retriedKey] == true ||
        _isSkipped(options)) {
      return handler.next(err);
    }

    final sentWith = options.headers['Authorization'];
    var current = _tokens.token;
    // Si otra petición ya renovó, se reintenta directo con el token actual.
    if (current == null || 'Bearer $current' == sentWith) {
      final bool refreshed;
      try {
        refreshed = await _coordinator.refresh();
      } on ApiError catch (cause) {
        // La sesión sigue: se propaga el 401 con la causa adjunta.
        return handler.next(err.copyWith(error: cause));
      }
      if (!refreshed) return handler.next(err);
      current = _tokens.token;
      if (current == null) return handler.next(err);
    }

    try {
      final response = await _dio.fetch<dynamic>(
        options.copyWith(
          headers: {...options.headers, 'Authorization': 'Bearer $current'},
          extra: {...options.extra, retriedKey: true},
        ),
      );
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  static bool _isSkipped(RequestOptions options) =>
      skippedPaths.contains(options.uri.path);
}
