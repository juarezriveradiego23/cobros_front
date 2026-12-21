import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

/// Fuente de verdad de la sesión.
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthRestoring();
  }

  Future<void> _restore() async {
    try {
      final user = await ref.read(authRepositoryProvider).restore();
      if (!ref.mounted) return;
      state = user == null ? const Unauthenticated() : Authenticated(user);
    } on ApiError catch (e) {
      if (!ref.mounted) return;
      state = Unauthenticated(
        e.isNetwork ? AuthFailure.networkMessage : AuthFailure.messageFor(e),
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = const Unauthenticated(AuthFailure.unknownMessage);
    }
  }

  /// `null` si entró; si no, el motivo.
  Future<AuthFailure?> login(
    String organizationCode,
    String username,
    String pin,
  ) async {
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .login(
            organizationCode: organizationCode,
            username: username,
            pin: pin,
          );
      try {
        await ref.read(organizationCodeStoreProvider).write(organizationCode);
        ref.invalidate(organizationCodeProvider);
      } catch (_) {
        // No guardar el código no impide entrar.
      }
      state = Authenticated(user);
      return null;
    } catch (e) {
      return AuthFailure.from(e);
    }
  }

  /// Con `account_locked` cierra la sesión local y el login muestra el aviso.
  Future<AuthFailure?> changePin(String currentPin, String newPin) async {
    final repository = ref.read(authRepositoryProvider);
    try {
      final user = await repository.changePin(
        currentPin: currentPin,
        newPin: newPin,
      );
      state = Authenticated(user);
      return null;
    } catch (e) {
      final failure = AuthFailure.from(e);
      if (failure.code == 'account_locked') {
        await repository.clearLocal();
        state = Unauthenticated(failure.message);
      }
      return failure;
    }
  }

  /// Aunque la API falle, la sesión local se borra.
  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const Unauthenticated();
  }

  /// La renovación falló (lo llama el interceptor). Idempotente.
  void sessionExpired() {
    if (state is Unauthenticated) return;
    ref.read(authRepositoryProvider).clearLocal().ignore();
    state = const Unauthenticated(AuthFailure.sessionExpiredMessage);
  }
}
