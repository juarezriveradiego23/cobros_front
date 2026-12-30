import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';

/// Inicio provisional: datos de la sesión y accesos según permisos.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Inicio')),
      body: user == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(user.displayName, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Usuario'),
                  subtitle: Text(user.username),
                ),
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Roles'),
                  subtitle: Text(
                    user.roles.isEmpty
                        ? 'Sin roles'
                        : user.roles.map((r) => r.name).join(', '),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.store_outlined),
                  title: const Text('Sucursal'),
                  subtitle: Text(user.branch?.name ?? 'Sin sucursal'),
                ),
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: const Text('Organización'),
                  subtitle: Text(
                    '${user.organization.name} (${user.organization.code})',
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (user.can('sales.create'))
                      FilledButton.icon(
                        key: const Key('home-pos'),
                        onPressed: () => context.push('/pos'),
                        icon: const Icon(Icons.point_of_sale),
                        label: const Text('Punto de venta'),
                      ),
                    if (user.can('cash.open'))
                      FilledButton.icon(
                        key: const Key('home-cash'),
                        onPressed: () => context.push('/cash'),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Caja'),
                      ),
                    if (user.can('sales.read'))
                      OutlinedButton.icon(
                        key: const Key('home-sales'),
                        onPressed: () => context.push('/sales'),
                        icon: const Icon(Icons.receipt_outlined),
                        label: const Text('Ventas'),
                      ),
                    if (user.can('payments.verify'))
                      OutlinedButton.icon(
                        key: const Key('home-pending-transfers'),
                        onPressed: () => context.push('/payments/pending'),
                        icon: const Icon(Icons.account_balance_outlined),
                        label: const Text('Transferencias por verificar'),
                      ),
                    if (user.can('payments.refund'))
                      OutlinedButton.icon(
                        key: const Key('home-refunds'),
                        onPressed: () => context.push('/refunds'),
                        icon: const Icon(Icons.currency_exchange),
                        label: const Text('Reembolsos'),
                      ),
                    if (user.can('reports.cash'))
                      OutlinedButton.icon(
                        key: const Key('home-cash-sessions'),
                        onPressed: () => context.push('/cash/sessions'),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Cortes'),
                      ),
                    if (user.can('cash_registers.manage'))
                      OutlinedButton.icon(
                        key: const Key('home-cash-registers'),
                        onPressed: () => context.push('/cash/registers'),
                        icon: const Icon(Icons.point_of_sale_outlined),
                        label: const Text('Cajas'),
                      ),
                    if (user.can('ticket_settings.manage'))
                      OutlinedButton.icon(
                        key: const Key('home-ticket-settings'),
                        onPressed: () => context.push('/settings/ticket'),
                        icon: const Icon(Icons.receipt_long),
                        label: const Text('Datos del ticket'),
                      ),
                    if (user.can('users.read'))
                      FilledButton.icon(
                        onPressed: () => context.push('/users'),
                        icon: const Icon(Icons.group_outlined),
                        label: const Text('Usuarios'),
                      ),
                    if (user.can('products.read'))
                      FilledButton.icon(
                        onPressed: () => context.push('/products'),
                        icon: const Icon(Icons.inventory_2_outlined),
                        label: const Text('Productos'),
                      ),
                    if (user.can('inventory.read'))
                      FilledButton.icon(
                        key: const Key('home-stock'),
                        onPressed: () => context.push('/inventory/stock'),
                        icon: const Icon(Icons.inventory_outlined),
                        label: const Text('Existencias'),
                      ),
                    if (user.can('inventory.read'))
                      OutlinedButton.icon(
                        key: const Key('home-adjustments'),
                        onPressed: () => context.push('/inventory/adjustments'),
                        icon: const Icon(Icons.playlist_add_check_outlined),
                        label: const Text('Ajustes'),
                      ),
                    if (user.can('inventory.read'))
                      OutlinedButton.icon(
                        key: const Key('home-transfers'),
                        onPressed: () => context.push('/inventory/transfers'),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: const Text('Transferencias'),
                      ),
                    if (user.can('warehouses.manage'))
                      OutlinedButton.icon(
                        key: const Key('home-warehouses'),
                        onPressed: () => context.push('/inventory/warehouses'),
                        icon: const Icon(Icons.warehouse_outlined),
                        label: const Text('Almacenes'),
                      ),
                    if (user.can('suppliers.read'))
                      OutlinedButton.icon(
                        key: const Key('home-suppliers'),
                        onPressed: () => context.push('/suppliers'),
                        icon: const Icon(Icons.storefront_outlined),
                        label: const Text('Proveedores'),
                      ),
                    if (user.can('purchases.read'))
                      OutlinedButton.icon(
                        key: const Key('home-purchases'),
                        onPressed: () => context.push('/purchases'),
                        icon: const Icon(Icons.shopping_cart_outlined),
                        label: const Text('Compras'),
                      ),
                    if (user.can('categories.manage'))
                      OutlinedButton.icon(
                        onPressed: () => context.push('/catalog/categories'),
                        icon: const Icon(Icons.category_outlined),
                        label: const Text('Categorías'),
                      ),
                    if (user.can('brands.manage'))
                      OutlinedButton.icon(
                        onPressed: () => context.push('/catalog/brands'),
                        icon: const Icon(Icons.sell_outlined),
                        label: const Text('Marcas'),
                      ),
                    if (user.can('units.manage'))
                      OutlinedButton.icon(
                        onPressed: () => context.push('/catalog/units'),
                        icon: const Icon(Icons.straighten_outlined),
                        label: const Text('Unidades'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/status'),
                      icon: const Icon(Icons.monitor_heart_outlined),
                      label: const Text('Estado del sistema'),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).logout(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
