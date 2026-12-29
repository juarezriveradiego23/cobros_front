import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/sale_calculator.dart';
import 'package:cobros_front/features/pos/presentation/cart_controller.dart';
import 'package:cobros_front/features/pos/presentation/checkout_controller.dart';
import 'package:cobros_front/features/pos/presentation/checkout_dialog.dart';
import 'package:cobros_front/features/pos/presentation/pos_providers.dart';
import 'package:cobros_front/features/pos/presentation/widgets/cart_view.dart';
import 'package:cobros_front/features/pos/presentation/widgets/pending_charge_banner.dart';
import 'package:cobros_front/features/pos/presentation/widgets/product_search_panel.dart';
import 'package:cobros_front/features/pos/presentation/widgets/supervisor_auth_dialog.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';

/// Ancho desde el que la búsqueda y el carrito van lado a lado.
const double posWideBreakpoint = 840;

/// Alto libre sobre el borde inferior para que un aviso flotante no tape la
/// barra de "Cobrar (F9)": 56 px en la vista ancha (botón de 40 + 16 de
/// relleno) y ~64 px en la angosta (12 + 40 + 12).
const double posActionBarClearance = 96;

/// Punto de venta (`/pos`, design §16.6): búsqueda, carrito con totales en
/// vivo y "Cobrar". Sin sesión de caja se oculta la búsqueda (R3); con un
/// cobro pendiente, el banner y el carrito en solo lectura. F2 enfoca la
/// búsqueda y F9 abre el cobro.
class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _searchFocus = FocusNode(debugLabel: 'pos-search');
  bool _retrying = false;

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  void _showMessage(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _done(SaleDetail sale) =>
      context.go('/pos/done/${sale.id}', extra: sale);

  bool _canCharge(CashSessionView? session, PosSetup? setup) {
    final cart = ref.read(cartControllerProvider);
    if (session == null || setup == null) return false;
    if (!cart.loaded || cart.locked || cart.cart.isEmpty) return false;
    return calculateCart(cart.cart, setup.settings.discountLimitPercent)
        is CalcOk;
  }

  Future<void> _charge() async {
    final session = ref.read(currentCashSessionProvider).value;
    final setup = ref.read(posSettingsProvider).value;
    if (!_canCharge(session, setup)) return;
    final outcome = await CheckoutDialog.show(context, methods: setup!.methods);
    if (!mounted) return;
    switch (outcome) {
      case CheckoutDone(:final sale):
        _done(sale);
      case CheckoutClosed(:final message):
        _showMessage(message);
        _searchFocus.requestFocus();
    }
  }

  Future<void> _applyRetry(ConfirmResult? result) async {
    switch (result) {
      case null:
        break;
      case ConfirmSucceeded(:final sale):
        _done(sale);
      case ConfirmNeedsSupervisor(:final failure):
        final next = await SupervisorAuthDialog.show(
          context,
          message: failure.message,
        );
        if (mounted) await _applyRetry(next);
      case ConfirmRetryable(:final failure):
        _showMessage(failure.message);
      case ConfirmRejected(:final failure):
        _showMessage(failure.message);
    }
  }

  Future<void> _retryPending() async {
    setState(() => _retrying = true);
    final result = await ref
        .read(checkoutControllerProvider.notifier)
        .retryPending();
    if (!mounted) return;
    setState(() => _retrying = false);
    await _applyRetry(result);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(currentCashSessionProvider);
    final setup = ref.watch(posSettingsProvider);
    final cart = ref.watch(cartControllerProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f2): () =>
            _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.f9): _charge,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Punto de venta'),
            actions: [
              if (session.value case final s?)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(child: Text(s.cashRegister.name)),
                ),
            ],
          ),
          body: switch ((session, setup)) {
            (AsyncError(:final error), _) ||
            (_, AsyncError(:final error)) => _ErrorView(
              message: SalesFailure.from(error).message,
              onRetry: () => ref
                ..invalidate(currentCashSessionProvider)
                ..invalidate(posSettingsProvider),
            ),
            (AsyncValue(hasValue: true), AsyncValue(hasValue: true))
                when cart.loaded =>
              _content(session.value, setup.value!, cart),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  Widget _content(CashSessionView? session, PosSetup setup, CartState cart) {
    final readOnly = session == null || cart.locked;
    final search = session == null
        ? const _OpenCashCard()
        : ProductSearchPanel(focusNode: _searchFocus);
    final cartView = CartView(settings: setup.settings, readOnly: readOnly);
    final banner = cart.locked
        ? PendingChargeBanner(
            busy: _retrying,
            onRetry: _retryPending,
            onDiscard: () =>
                ref.read(checkoutControllerProvider.notifier).discardPending(),
          )
        : null;
    final canCharge = _canCharge(session, setup);
    final chargeButton = FilledButton.icon(
      key: const Key('pos-charge'),
      onPressed: canCharge ? _charge : null,
      icon: const Icon(Icons.point_of_sale),
      label: const Text('Cobrar (F9)'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= posWideBreakpoint) {
          return Column(
            children: [
              ?banner,
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: search),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: cartView),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: chargeButton,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        final count = cart.cart.lines.length;
        final preview = calculateCart(
          cart.cart,
          setup.settings.discountLimitPercent,
        );
        return DefaultTabController(
          length: 2,
          child: Column(
            children: [
              ?banner,
              TabBar(
                tabs: [
                  const Tab(text: 'Productos'),
                  Tab(text: 'Carrito ($count)'),
                ],
              ),
              Expanded(child: TabBarView(children: [search, cartView])),
              Material(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview is CalcOk
                              ? 'Total ${formatMxn(preview.total)}'
                              : '',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      chargeButton,
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Sin sesión: en lugar de la búsqueda (R3).
class _OpenCashCard extends StatelessWidget {
  const _OpenCashCard();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Card(
        key: const Key('pos-no-session'),
        margin: const EdgeInsets.all(24),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No tienes la caja abierta'),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('pos-open-cash'),
                onPressed: () => context.push('/cash'),
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('Abrir caja'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
      ],
    ),
  );
}
