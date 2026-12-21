import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/change_pin_page.dart';
import 'package:cobros_front/features/auth/presentation/home_page.dart';
import 'package:cobros_front/features/auth/presentation/login_page.dart';
import 'package:cobros_front/features/auth/presentation/splash_page.dart';
import 'package:cobros_front/features/health/presentation/health_page.dart';
import 'package:cobros_front/features/users/presentation/user_detail_page.dart';
import 'package:cobros_front/features/users/presentation/user_form_page.dart';
import 'package:cobros_front/features/users/presentation/users_list_page.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen<AuthState>(authControllerProvider, (_, next) => auth.value = next);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) => authRedirect(auth.value, state.uri.path),
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/change-pin',
        builder: (context, state) => const ChangePinPage(),
      ),
      GoRoute(path: '/', builder: (context, state) => const HomePage()),
      GoRoute(
        path: '/users',
        builder: (context, state) => const UsersListPage(),
        routes: [
          // 'new' antes de ':id' para que no se tome como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const UserFormPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                UserDetailPage(userId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(path: '/status', builder: (context, state) => const HealthPage()),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    auth.dispose();
  });
  return router;
});

const Set<String> _sessionPages = {'/login', '/splash', '/change-pin'};

/// Redirección según la sesión; `null` deja pasar.
String? authRedirect(AuthState auth, String location) {
  switch (auth) {
    case AuthRestoring():
      return location == '/splash' ? null : '/splash';
    case Unauthenticated():
      return location == '/login' || location == '/status' ? null : '/login';
    case Authenticated(:final user):
      if (user.mustChangePin) {
        return location == '/change-pin' ? null : '/change-pin';
      }
      if (_sessionPages.contains(location)) return '/';
      final isUsers = location == '/users' || location.startsWith('/users/');
      if (isUsers && !user.can('users.read')) return '/';
      if (location == '/users/new' && !user.can('users.create')) {
        return '/users';
      }
      return null;
  }
}
