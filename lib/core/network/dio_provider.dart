import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/core/network/dio_factory.dart';

/// Cliente HTTP compartido apuntando a [AppConfig.apiBaseUrl].
final dioProvider = Provider<Dio>((ref) {
  final dio = createDio(AppConfig.apiBaseUrl);
  ref.onDispose(dio.close);
  return dio;
});
