import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cobros_front/features/auth/domain/auth_state.dart';
import 'package:cobros_front/features/auth/domain/current_user.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/auth/presentation/change_pin_page.dart';
import 'package:cobros_front/features/auth/presentation/home_page.dart';
import 'package:cobros_front/features/auth/presentation/login_page.dart';
import 'package:cobros_front/features/auth/presentation/splash_page.dart';
import 'package:cobros_front/features/cash/presentation/cash_page.dart';
import 'package:cobros_front/features/cash/presentation/cash_registers_page.dart';
import 'package:cobros_front/features/cash/presentation/cash_report_page.dart';
import 'package:cobros_front/features/cash/presentation/cash_sessions_page.dart';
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
import 'package:cobros_front/features/inventory/presentation/receive_transfer_page.dart';
import 'package:cobros_front/features/inventory/presentation/stock_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/transfer_detail_page.dart';
import 'package:cobros_front/features/inventory/presentation/transfer_form_page.dart';
import 'package:cobros_front/features/inventory/presentation/transfers_list_page.dart';
import 'package:cobros_front/features/inventory/presentation/warehouses_page.dart';
import 'package:cobros_front/features/pos/presentation/pos_page.dart';
import 'package:cobros_front/features/pos/presentation/sale_completed_page.dart';
import 'package:cobros_front/features/purchases/domain/purchase_permissions.dart';
import 'package:cobros_front/features/purchases/presentation/purchase_order_detail_page.dart';
import 'package:cobros_front/features/purchases/presentation/purchase_order_form_page.dart';
import 'package:cobros_front/features/purchases/presentation/purchase_orders_list_page.dart';
import 'package:cobros_front/features/purchases/presentation/receive_purchase_page.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/presentation/pending_transfers_page.dart';
import 'package:cobros_front/features/sales/presentation/refunds_page.dart';
import 'package:cobros_front/features/sales/presentation/sale_detail_page.dart';
import 'package:cobros_front/features/sales/presentation/sales_list_page.dart';
import 'package:cobros_front/features/sales/presentation/ticket_settings_page.dart';
import 'package:cobros_front/features/suppliers/presentation/supplier_form_page.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_list_page.dart';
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
        path: '/inventory/transfers',
        builder: (context, state) => const TransfersListPage(),
        routes: [
          // 'new' antes de ':id' para que no se tome como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const TransferFormPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                TransferDetailPage(transferId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) =>
                    TransferFormPage(transferId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'receive',
                builder: (context, state) => ReceiveTransferPage(
                  transferId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/inventory/warehouses',
        builder: (context, state) => const WarehousesPage(),
      ),
      // Rutas planas: abrir el corte no construye la lista de sesiones (que
      // exige otro permiso) ni la caja debajo.
      GoRoute(path: '/pos', builder: (context, state) => const PosPage()),
      GoRoute(
        path: '/pos/done/:saleId',
        builder: (context, state) => SaleCompletedPage(
          saleId: state.pathParameters['saleId']!,
          sale: state.extra is SaleDetail ? state.extra! as SaleDetail : null,
        ),
      ),
      GoRoute(path: '/cash', builder: (context, state) => const CashPage()),
      GoRoute(
        path: '/cash/registers',
        builder: (context, state) => const CashRegistersPage(),
      ),
      GoRoute(
        path: '/cash/sessions',
        builder: (context, state) => const CashSessionsPage(),
      ),
      GoRoute(
        path: '/cash/sessions/:id',
        builder: (context, state) =>
            CashReportPage(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/sales',
        builder: (context, state) => SalesListPage(
          cashSessionId: state.uri.queryParameters['cashSessionId'],
        ),
      ),
      // Plana: el kardex y las transferencias abren el detalle sin la lista.
      GoRoute(
        path: '/sales/:id',
        builder: (context, state) =>
            SaleDetailPage(saleId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/payments/pending',
        builder: (context, state) => const PendingTransfersPage(),
      ),
      GoRoute(
        path: '/refunds',
        builder: (context, state) => const RefundsPage(),
      ),
      GoRoute(
        path: '/suppliers',
        builder: (context, state) => const SuppliersListPage(),
        routes: [
          // 'new' antes de ':id' para que no se tome como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const SupplierFormPage(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) =>
                SupplierFormPage(supplierId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/purchases',
        builder: (context, state) => const PurchaseOrdersListPage(),
        routes: [
          // 'new' y 'direct' antes de ':id' para que no se tomen como id.
          GoRoute(
            path: 'new',
            builder: (context, state) => const PurchaseOrderFormPage(),
          ),
          GoRoute(
            path: 'direct',
            builder: (context, state) =>
                const PurchaseOrderFormPage(mode: PurchaseFormMode.direct),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) => PurchaseOrderDetailPage(
              purchaseOrderId: state.pathParameters['id']!,
            ),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) => PurchaseOrderFormPage(
                  purchaseOrderId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: 'receive',
                builder: (context, state) => ReceivePurchasePage(
                  purchaseOrderId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings/ticket',
        builder: (context, state) => const TicketSettingsPage(),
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

/// Alta (`<base>/new`) o acción sobre un documento (`<base>/:id/<acción>`,
/// con la acción en [actions]).
bool _isDocumentForm(
  String location,
  String base, [
  Set<String> actions = const {'edit'},
]) {
  if (!location.startsWith('$base/')) return false;
  final rest = location.substring(base.length + 1).split('/');
  return (rest.length == 1 && rest.first == 'new') ||
      (rest.length == 2 && actions.contains(rest.last));
}

/// Ruta y permiso de las pantallas de venta y caja (design §16.5) salvo
/// `/cash/sessions/<id>`, que admite `reports.cash` o `cash.close`.
const Map<String, String> _commercePages = {
  '/pos': 'sales.create',
  '/cash': 'cash.open',
  '/cash/sessions': 'reports.cash',
  '/cash/registers': 'cash_registers.manage',
  '/sales': 'sales.read',
  '/payments/pending': 'payments.verify',
  '/refunds': 'payments.refund',
  '/settings/ticket': 'ticket_settings.manage',
};

/// Redirige a `/` si falta el permiso de una pantalla de venta o caja.
String? _commerceRedirect(CurrentUser user, String location) {
  final needed = _commercePages[location];
  if (needed != null) return user.can(needed) ? null : '/';
  if (location.startsWith('/pos/') && !user.can('sales.create')) return '/';
  if (location.startsWith('/sales/') && !user.can('sales.read')) return '/';
  if (location.startsWith('/cash/sessions/') &&
      !user.can('reports.cash') &&
      !user.can('cash.close')) {
    return '/';
  }
  return null;
}

/// Proveedores y compras (design de compras §15.6).
String? _purchasesRedirect(CurrentUser user, String location) {
  final isSuppliers =
      location == '/suppliers' || location.startsWith('/suppliers/');
  if (isSuppliers && !user.can('suppliers.read')) return '/';
  if (location == '/suppliers/new' && !user.can('suppliers.manage')) {
    return '/suppliers';
  }
  final isPurchases =
      location == '/purchases' || location.startsWith('/purchases/');
  if (isPurchases && !user.can('purchases.read')) return '/';
  if (_isDocumentForm(location, '/purchases') &&
      !canEditPurchaseDraft(user.permissions)) {
    return '/purchases';
  }
  if (location == '/purchases/direct' && !canReceiveDirect(user.permissions)) {
    return '/purchases';
  }
  final parts = location.split('/');
  if (parts.length == 4 &&
      parts[1] == 'purchases' &&
      parts[3] == 'receive' &&
      !user.can('purchases.receive')) {
    return '/purchases/${parts[2]}';
  }
  return null;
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
      if (location == '/inventory/warehouses' &&
          !user.can('warehouses.manage')) {
        return '/';
      }
      if (_isDocumentForm(location, '/inventory/adjustments') &&
          !user.can('inventory.adjust')) {
        return '/inventory/adjustments';
      }
      if (_isDocumentForm(location, '/inventory/transfers', const {
            'edit',
            'receive',
          }) &&
          !user.can('inventory.transfer')) {
        return '/inventory/transfers';
      }
      final commerceRedirect = _commerceRedirect(user, location);
      if (commerceRedirect != null) return commerceRedirect;
      final purchasesRedirect = _purchasesRedirect(user, location);
      if (purchasesRedirect != null) return purchasesRedirect;
      // /scan solo exige sesión.
      return null;
  }
}
