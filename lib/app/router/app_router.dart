import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/change_pin_page.dart';
import 'package:cobros_front/features/auth/presentation/home_page.dart';
import 'package:cobros_front/features/auth/presentation/login_page.dart';
import 'package:cobros_front/features/auth/presentation/splash_page.dart';
import 'package:cobros_front/features/catalog/presentation/barcode_scanner_page.dart';
import 'package:cobros_front/features/catalog/presentation/product_detail_page.dart';
import 'package:cobros_front/features/catalog/presentation/product_form_page.dart';
import 'package:cobros_front/features/catalog/presentation/products_list_page.dart';
import 'package:cobros_front/features/catalog/presentation/taxonomy_pages.dart';
import 'package:cobros_front/features/health/presentation/health_page.dart';
import 'package:cobros_front/features/inventory/presentation/adjustment_detail_page.dart';
import 'package:cobros_front/features/inventory/presentation/adjustment_form_page.dart';
import 'package:cobros_front/features/inventory/presentation/adjustments_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/kardex_page.dart';
import 'package:cobros_front/features/inventory/presentation/stock_list_page.dart';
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
      GoRoute(
        path: '/products',
        builder: (context, state) => const ProductsListPage(),
        routes: [
          // 'new' antes de ':id' para que no se tome como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const ProductFormPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                ProductDetailPage(productId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) =>
                    ProductFormPage(productId: state.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/catalog/categories',
        builder: (context, state) => const CategoriesPage(),
      ),
      GoRoute(
        path: '/catalog/brands',
        builder: (context, state) => const BrandsPage(),
      ),
      GoRoute(
        path: '/catalog/units',
        builder: (context, state) => const UnitsPage(),
      ),
      GoRoute(
        path: '/inventory/stock',
        builder: (context, state) => const StockListPage(),
      ),
      GoRoute(
        path: '/inventory/kardex/:variantId/:warehouseId',
        builder: (context, state) => KardexPage(
          variantId: state.pathParameters['variantId']!,
          warehouseId: state.pathParameters['warehouseId']!,
        ),
      ),
      GoRoute(
        path: '/inventory/adjustments',
        builder: (context, state) => const AdjustmentsListPage(),
        routes: [
          // 'new' antes de ':id' para que no se tome como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const AdjustmentFormPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                AdjustmentDetailPage(adjustmentId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) => AdjustmentFormPage(
                  adjustmentId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/scan',
        builder: (context, state) => const BarcodeScannerPage(),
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

/// Páginas de administración del catálogo y el permiso que exigen.
const Map<String, String> _catalogAdminPages = {
  '/catalog/categories': 'categories.manage',
  '/catalog/brands': 'brands.manage',
  '/catalog/units': 'units.manage',
};

/// Alta (`<base>/new`) o edición (`<base>/:id/edit`) de un documento.
bool _isDocumentForm(String location, String base) {
  if (!location.startsWith('$base/')) return false;
  final rest = location.substring(base.length + 1).split('/');
  return (rest.length == 1 && rest.first == 'new') ||
      (rest.length == 2 && rest.last == 'edit');
}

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
      final isProducts =
          location == '/products' || location.startsWith('/products/');
      if (isProducts && !user.can('products.read')) return '/';
      if (location == '/products/new' && !user.can('products.create')) {
        return '/products';
      }
      if (location.startsWith('/products/') &&
          location.endsWith('/edit') &&
          !user.can('products.update')) {
        return location.substring(0, location.length - '/edit'.length);
      }
      final needed = _catalogAdminPages[location];
      if (needed != null && !user.can(needed)) return '/';
      final isInventory =
          location == '/inventory' || location.startsWith('/inventory/');
      if (isInventory && !user.can('inventory.read')) return '/';
      if (_isDocumentForm(location, '/inventory/adjustments') &&
          !user.can('inventory.adjust')) {
        return '/inventory/adjustments';
      }
      // /scan solo exige sesión.
      return null;
  }
}
