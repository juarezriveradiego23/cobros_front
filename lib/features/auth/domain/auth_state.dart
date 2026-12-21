import 'package:cobros_front/features/auth/domain/current_user.dart';

/// Estado de la sesión. Lo usan el router (redirecciones) y las pantallas.
sealed class AuthState {
  const AuthState();
}

/// Al arrancar, mientras se intenta recuperar la sesión guardada.
final class AuthRestoring extends AuthState {
  const AuthRestoring();
}

/// Sin sesión. [message] explica por qué, si hace falta (sesión expirada,
/// cuenta bloqueada, sin conexión).
final class Unauthenticated extends AuthState {
  const Unauthenticated([this.message]);

  final String? message;
}

final class Authenticated extends AuthState {
  const Authenticated(this.user);

  final CurrentUser user;
}
