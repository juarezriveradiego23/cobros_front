import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';
import 'package:cobros_front/features/purchases/domain/due_date.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/domain/receipt_amounts.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/invoice_fields.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/payment_terms_fields.dart';

/// Aviso de una recepción que deja partidas con pendiente.
String partialReceiptNotice(int pending) => pending == 1
    ? 'Quedará 1 partida pendiente; la orden quedará parcialmente recibida'
    : 'Quedarán $pending partidas pendientes; la orden quedará parcialmente '
          'recibida';

/// Recepción de una orden autorizada o parcialmente recibida
/// (`/purchases/:id/receive`): una fila por partida con pendiente, precargada
/// con el pendiente; factura, condición de pago (por defecto la del
/// proveedor) y vencimiento en vivo; importes con [receiptAmounts] solo con
/// `inventory.read_costs`. "Confirmar recepción" está deshabilitado con
/// errores o si todo es 0. El cuerpo se arma antes de abrir
/// [ConfirmOperationDialog], así que un reintento manda lo mismo con la misma
/// clave. Cierra con `true` al recibir.
class ReceivePurchasePage extends ConsumerStatefulWidget {
  const ReceivePurchasePage({super.key, required this.purchaseOrderId});

  final String purchaseOrderId;

  @override
  ConsumerState<ReceivePurchasePage> createState() =>
      _ReceivePurchasePageState();
}

class _ReceivePurchasePageState extends ConsumerState<ReceivePurchasePage> {
  final Map<String, TextEditingController> _received = {};
  final _invoiceFolio = TextEditingController();
  final _creditDays = TextEditingController();
  PurchaseOrderDetail? _order;
  String? _invoiceDate;
  PaymentTerms _terms = PaymentTerms.cash;
  bool _loading = true;
  String? _loadError;
  InventoryFailure? _failure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _received.values) {
      c.dispose();
    }
    _invoiceFolio.dispose();
    _creditDays.dispose();
    super.dispose();
  }

  /// Partidas con pendiente (las únicas que se reciben).
  List<PurchaseItemView> _rows(PurchaseOrderDetail d) => [
    for (final item in d.items)
      if (item.pendingQuantity > Decimal.zero) item,
  ];

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final d = await ref
          .read(purchasesApiProvider)
          .get(widget.purchaseOrderId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!d.status.isReceivable) {
          _order = null;
          _loadError =
              'Solo se puede recibir una orden autorizada o parcialmente '
              'recibida.';
          return;
        }
        final first = _order == null;
        _order = d;
        for (final c in _received.values) {
          c.dispose();
        }
        _received.clear();
        for (final item in _rows(d)) {
          _received[item.id] = TextEditingController(
            text: quantityToInput(item.pendingQuantity, item.unit.precision),
          );
        }
        if (first) {
          final days = d.supplier.creditDays;
          _terms = defaultPaymentTerms(days);
          _creditDays.text = days > 0 ? '$days' : '';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = PurchaseFailure.from(e).message;
      });
    }
  }

  Decimal? _receivedOf(PurchaseItemView item) => parseQuantityInput(
    _received[item.id]!.text,
    item.unit.precision,
    allowZero: true,
  );

  /// Error de la fila: formato/precisión o más que lo pendiente.
  String? _problem(PurchaseItemView item) {
    final text = _received[item.id]!.text;
    final format = quantityProblem(text, item.unit.precision, allowZero: true);
    if (format != null) return format;
    if (Decimal.parse(text.trim()) > item.pendingQuantity) {
      return 'No puede pasar de lo pendiente '
          '(${item.unit.format(item.pendingQuantity)})';
    }
    return null;
  }

  String? get _due => receiptDueDate(
    terms: _terms,
    creditDays: _creditDays.text,
    invoiceDate: _invoiceDate,
    receivedOn: localDate(DateTime.now()),
  );

  /// Importes de recibir [received] de [item] (con costos y > 0).
  ReceiptAmounts? _amounts(PurchaseItemView item, Decimal? received) {
    final unitCost = item.unitCost;
    final gross = item.grossAmount;
    final discount = item.discountAmount;
    if (received == null ||
        received <= Decimal.zero ||
        received > item.pendingQuantity ||
        unitCost == null ||
        gross == null ||
        discount == null) {
      return null;
    }
    return receiptAmounts(
      ReceiptLineInput(
        quantity: item.quantity,
        unitCost: unitCost,
        taxProfile: item.taxProfile,
        discount: item.discount,
        grossAmount: gross,
        discountAmount: discount,
      ),
      item.receivedQuantity,
      received,
    );
  }

  Future<void> _confirm(PurchaseOrderDetail d) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final rows = _rows(d);
    // Todo se lee antes de abrir el diálogo (design de compras §15.4).
    final draft = ReceiptDraft(
      items: [
        for (final item in rows)
          ReceiptLineDraft(
            itemId: item.id,
            quantity: _receivedOf(item)!,
            precision: item.unit.precision,
          ),
      ],
      terms: ReceiptTermsDraft(
        invoiceFolio: _invoiceFolio.text,
        invoiceDate: _invoiceDate,
        paymentTerms: _terms,
        creditDays: _terms == PaymentTerms.credit
            ? int.parse(_creditDays.text.trim())
            : null,
      ),
    );
    final pending = rows
        .where((i) => _receivedOf(i)! < i.pendingQuantity)
        .length;
    final receiving = rows.where((i) => _receivedOf(i)! > Decimal.zero).length;
    final folio = _invoiceFolio.text.trim();
    final due = _due;
    final api = ref.read(purchasesApiProvider);
    setState(() => _failure = null);
    final outcome = await ConfirmOperationDialog.show<ReceiptOperationResult>(
      context,
      title: 'Recibir ${d.folio}',
      summary: Column(
        key: const Key('receive-purchase-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$receiving ${receiving == 1 ? 'partida' : 'partidas'} '
            'con mercancía',
          ),
          Text(folio.isEmpty ? 'Sin factura' : 'Factura $folio'),
          Text(
            _terms == PaymentTerms.cash
                ? 'Contado'
                : 'Crédito ${_creditDays.text.trim()} días'
                      '${due == null ? '' : ' · vence ${formatDayText(due)}'}',
          ),
          if (pending > 0) Text(partialReceiptNotice(pending)),
        ],
      ),
      confirmLabel: 'Recibir',
      failureFrom: PurchaseFailure.from,
      run: (key) => api.receive(d.id, draft, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded(:final result):
        messenger.showSnackBar(
          SnackBar(
            content: Text('Recepción ${result.receiptFolio} registrada'),
          ),
        );
        ref.invalidate(purchaseOrderDetailProvider(d.id));
        navigator.pop(true);
      case OperationFailed(:final failure):
        setState(() => _failure = failure);
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        if (failure.code == 'invalid_document_state') {
          ref.invalidate(purchaseOrderDetailProvider(d.id));
          await _load();
        }
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _order;
    return Scaffold(
      appBar: AppBar(title: const Text('Recibir mercancía')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : d == null
          ? Center(child: Text(_loadError ?? '', textAlign: TextAlign.center))
          : _buildForm(d),
    );
  }

  Widget _buildForm(PurchaseOrderDetail d) {
    final colors = Theme.of(context).colorScheme;
    final showCosts =
        (ref.watch(currentUserProvider)?.can('inventory.read_costs') ??
            false) &&
        d.showsCosts;
    final rows = _rows(d);
    final failure = _failure;
    final hasErrors = rows.any((i) => _problem(i) != null);
    final allZero =
        !hasErrors && rows.every((i) => _receivedOf(i)! == Decimal.zero);
    final termsInvalid =
        _terms == PaymentTerms.credit &&
        creditDaysInputProblem(_creditDays.text) != null;
    final pending = hasErrors
        ? 0
        : rows.where((i) => _receivedOf(i)! < i.pendingQuantity).length;
    var total = Decimal.zero;
    var anyAmount = false;
    final children = <Widget>[];
    for (final item in rows) {
      final amounts = showCosts ? _amounts(item, _receivedOf(item)) : null;
      if (amounts != null) {
        total += amounts.totalAmount;
        anyAmount = true;
      }
      children.add(
        Card(
          key: Key('receive-item-${item.line}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${item.line}. ${item.description} (${item.sku})'),
                Text(
                  'Pedida ${item.unit.format(item.quantity)} · Recibida '
                  '${item.unit.format(item.receivedQuantity)} · Pendiente '
                  '${item.unit.format(item.pendingQuantity)}',
                ),
                QuantityField(
                  key: Key('receive-${item.line}-quantity'),
                  controller: _received[item.id]!,
                  precision: item.unit.precision,
                  symbol: item.unit.symbol,
                  label: 'Se recibe',
                  allowZero: true,
                  errorText: _problem(item),
                  onChanged: (_) => setState(() => _failure = null),
                ),
                if (amounts != null)
                  Text(
                    'Importe ${formatMxn(amounts.netAmount)} + IVA '
                    '${formatMxn(amounts.taxAmount)} = '
                    '${formatMxn(amounts.totalAmount)}',
                    key: Key('receive-${item.line}-amount'),
                  ),
                if (failure != null && failure.line == item.line)
                  Text(
                    failure.message,
                    key: Key('receive-${item.line}-error'),
                    style: TextStyle(color: colors.error),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(d.folio, style: Theme.of(context).textTheme.headlineSmall),
        Text('${d.supplier.displayName} · ${d.warehouse.label}'),
        const SizedBox(height: 16),
        ...children,
        if (showCosts && anyAmount)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Total de la recepción ${formatMxn(total)}',
              key: const Key('receive-total'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        const SizedBox(height: 16),
        Text('Factura', style: Theme.of(context).textTheme.titleMedium),
        InvoiceFields(
          folio: _invoiceFolio,
          date: _invoiceDate,
          onDateChanged: (value) => setState(() => _invoiceDate = value),
        ),
        const SizedBox(height: 12),
        Text(
          'Condición de pago',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        PaymentTermsFields(
          terms: _terms,
          creditDays: _creditDays,
          due: _due,
          onTermsChanged: (t) => setState(() {
            _terms = t;
            final days = d.supplier.creditDays;
            if (t == PaymentTerms.credit &&
                _creditDays.text.trim().isEmpty &&
                days > 0) {
              _creditDays.text = '$days';
            }
          }),
          onChanged: () => setState(() {}),
        ),
        if (pending > 0) ...[
          const SizedBox(height: 12),
          Text(
            partialReceiptNotice(pending),
            key: const Key('receive-partial-notice'),
          ),
        ],
        if (failure != null && failure.line == null) ...[
          const SizedBox(height: 8),
          Text(
            failure.message,
            key: const Key('receive-error'),
            style: TextStyle(color: colors.error),
          ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('receive-purchase-confirm'),
            onPressed: hasErrors || allZero || termsInvalid
                ? null
                : () => _confirm(d),
            child: const Text('Confirmar recepción'),
          ),
        ),
      ],
    );
  }
}
