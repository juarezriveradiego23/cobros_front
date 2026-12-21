import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/core/network/auth_interceptor.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/core/network/http_adapter.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

/// Dio para login, refresh y logout: sin interceptor de auth, así que no puede
/// entrar en bucle. En web lleva `X-Cobros-Client: web`.
Dio createAuthDio(String baseUrl, ClientKind clientKind) {
  final dio = createDio(baseUrl);
  configureHttpAdapter(dio);
  if (clientKind == ClientKind.web) {
    dio.options.headers[clientHeader] = webClientValue;
  }
  return dio;
}

final authDioProvider = Provider<Dio>((ref) {
  final dio = createAuthDio(
    AppConfig.apiBaseUrl,
    ref.watch(clientKindProvider),
  );
  ref.onDispose(dio.close);
  return dio;
});

/// Cliente HTTP compartido apuntando a [AppConfig.apiBaseUrl], con el access
/// token y la renovación única ante 401.
final dioProvider = Provider<Dio>((ref) {
  final dio = createDio(AppConfig.apiBaseUrl);
  configureHttpAdapter(dio);
  final coordinator = RefreshCoordinator(
    refresh: () => ref.read(tokenRefresherProvider).refresh(),
    // Se lee al ejecutarse, no al construir: rompe el ciclo dio→repo→dio.
    onSessionExpired: () =>
        ref.read(authControllerProvider.notifier).sessionExpired(),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio,
      tokens: ref.watch(accessTokenHolderProvider),
      coordinator: coordinator,
    ),
  );
  ref.onDispose(dio.close);
  return dio;
});
