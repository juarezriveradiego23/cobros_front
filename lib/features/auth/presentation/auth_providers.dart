import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/app/config/app_config.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/core/network/client_kind.dart';
import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/core/security/access_token_holder.dart';
import 'package:cobros_front/core/security/secure_storage_provider.dart';
import 'package:cobros_front/core/security/token_storage.dart';
import 'package:cobros_front/features/auth/data/account_api.dart';
import 'package:cobros_front/features/auth/data/auth_repository.dart';
import 'package:cobros_front/features/auth/data/organization_code_store.dart';
import 'package:cobros_front/features/auth/data/session_api.dart';
import 'package:cobros_front/features/auth/data/token_refresher.dart';
import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';
import 'package:cobros_front/features/auth/presentation/auth_controller.dart';

/// Web o nativo. Se sobrescribe en pruebas.
final clientKindProvider = Provider<ClientKind>(
  (ref) => kIsWeb ? ClientKind.web : ClientKind.native,
);

/// Web: el refresh vive en la cookie HttpOnly; nativo: almacenamiento cifrado.
final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => ref.watch(clientKindProvider) == ClientKind.web
      ? const NoopTokenStorage()
      : SecureTokenStorage(ref.watch(secureStorageProvider)),
);

final accessTokenHolderProvider = Provider<AccessTokenHolder>(
  (ref) => AccessTokenHolder(),
);

final sessionApiProvider = Provider<SessionApi>(
  (ref) => SessionApi(ref.watch(authDioProvider)),
);

final accountApiProvider = Provider<AccountApi>(
  (ref) => AccountApi(ref.watch(dioProvider), ref.watch(clientKindProvider)),
);

final tokenRefresherProvider = Provider<TokenRefresher>(
  (ref) => TokenRefresher(
    api: ref.watch(sessionApiProvider),
    storage: ref.watch(tokenStorageProvider),
    tokens: ref.watch(accessTokenHolderProvider),
    clientKind: ref.watch(clientKindProvider),
  ),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    sessionApi: ref.watch(sessionApiProvider),
    accountApi: ref.watch(accountApiProvider),
    refresher: ref.watch(tokenRefresherProvider),
    storage: ref.watch(tokenStorageProvider),
    tokens: ref.watch(accessTokenHolderProvider),
    clientKind: ref.watch(clientKindProvider),
  ),
);

final organizationCodeStoreProvider = Provider<OrganizationCodeStore>(
  (ref) => OrganizationCodeStore(ref.watch(appDatabaseProvider)),
);

/// Código de organización del login: el último usado con éxito o, si no hay,
/// `ORGANIZATION_CODE`.
final organizationCodeProvider = FutureProvider<String>((ref) async {
  final saved = await ref.watch(organizationCodeStoreProvider).read();
  return saved ?? AppConfig.organizationCode;
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Usuario de la sesión, o `null` si no hay.
final currentUserProvider = Provider<CurrentUser?>(
  (ref) => switch (ref.watch(authControllerProvider)) {
    Authenticated(:final user) => user,
    _ => null,
  },
);
