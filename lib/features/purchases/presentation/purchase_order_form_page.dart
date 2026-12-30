import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/variant_picker_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/warehouse_dropdown.dart';
import 'package:cobros_front/features/purchases/domain/due_date.dart';
import 'package:cobros_front/features/purchases/domain/purchase_calculator.dart';
import 'package:cobros_front/features/purchases/domain/purchase_failure.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/purchases/presentation/purchases_providers.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/invoice_fields.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/payment_terms_fields.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/purchase_line_editor.dart';
import 'package:cobros_front/features/purchases/presentation/widgets/purchase_totals_view.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart'
    show singleVariantName;
import 'package:cobros_front/features/suppliers/presentation/widgets/supplier_picker_dialog.dart';

/// Borrador (`/purchases/new`, `/purchases/:id/edit`) o recepción directa
/// (`/purchases/direct`).
enum PurchaseFormMode { draft, direct }

/// Máximo de partidas de un documento (como la API).
const int maxPurchaseLines = 200;

const int purchaseNotesMax = 1000;

String _title(String productName, String variantName) =>
    variantName == singleVariantName || variantName.isEmpty
    ? productName
    : '$productName $variantName';

/// Formulario de la orden de compra: proveedor, almacén destino (al editar,
/// solo los de su sucursal), partidas con totales en vivo
/// ([calculatePurchase]) y, en borrador, notas y fecha esperada. Guardar
/// cierra con el id (alta) o `true` (edición). En [PurchaseFormMode.direct]
/// agrega factura y condición de pago, y "Registrar recepción" confirma con
/// [ConfirmOperationDialog] y cierra con el id de la orden.
class PurchaseOrderFormPage extends ConsumerStatefulWidget {
  const PurchaseOrderFormPage({
    super.key,
    this.mode = PurchaseFormMode.draft,
    this.purchaseOrderId,
  });

  final PurchaseFormMode mode;
  final String? purchaseOrderId;

  @override
  ConsumerState<PurchaseOrderFormPage> createState() =>
      _PurchaseOrderFormPageState();
}

class _PurchaseOrderFormPageState extends ConsumerState<PurchaseOrderFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _notes = TextEditingController();
  final _invoiceFolio = TextEditingController();
  final _creditDays = TextEditingController();
  final List<PurchaseLineFields> _lines = [];
  ({String id, String name, int creditDays})? _supplier;
  String? _warehouseId;

  /// Sucursal de la orden al editar (D11).
  String? _branchId;
  String? _expectedDate;
  String? _invoiceDate;
  PaymentTerms _terms = PaymentTerms.cash;
  bool _loading = false;
  String? _loadError;
  bool _saving = false;

  /// Error de la API sin partida.
  String? _error;

  bool get _editing => widget.purchaseOrderId != null;
  bool get _direct => widget.mode == PurchaseFormMode.direct;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    _invoiceFolio.dispose();
    _creditDays.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final d = await ref
          .read(purchasesApiProvider)
          .get(widget.purchaseOrderId!);
      if (!mounted) return;
      if (d.status != PurchaseOrderStatus.draft) {
        setState(() {
          _loading = false;
          _loadError = 'Solo se puede editar una orden en borrador.';
        });
        return;
      }
      setState(() {
        _loading = false;
        _supplier = (
          id: d.supplier.id,
          name: d.supplier.displayName,
          creditDays: d.supplier.creditDays,
        );
        _warehouseId = d.warehouse.id;
        _branchId = d.branch.id;
        _notes.text = d.notes ?? '';
        _expectedDate = d.expectedDate;
        for (final item in d.items) {
          _lines.add(
            PurchaseLineFields(
              variantId: item.variantId,
              title: item.description,
              sku: item.sku,
              unit: item.unit,
              taxProfile: item.taxProfile,
              quantity: quantityToInput(item.quantity, item.unit.precision),
              unitCost: item.unitCost?.toStringAsFixed(costScale) ?? '',
              discount: item.discount,
            ),
          );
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

  Future<void> _pickSupplier() async {
    final s = await SupplierPickerDialog.show(context);
    if (s == null || !mounted) return;
    setState(() {
      _supplier = (id: s.id, name: s.displayName, creditDays: s.creditDays);
      _terms = defaultPaymentTerms(s.creditDays);
      _creditDays.text = s.creditDays > 0 ? '${s.creditDays}' : '';
      _error = null;
    });
  }

  Future<void> _pickExpectedDate() async {
    final now = DateTime.now();
    final current = _expectedDate;
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      initialDate: current == null ? now : DateTime.parse(current),
    );
    if (picked != null && mounted) {
      setState(() => _expectedDate = localDate(picked));
    }
  }

  Future<void> _addLine() async {
    final warehouseId = _warehouseId;
    if (warehouseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige primero el almacén destino')),
      );
      return;
    }
    final option = await VariantPickerDialog.show(
      context,
      warehouseId: warehouseId,
      excludeVariantIds: {for (final l in _lines) l.variantId},
    );
    if (option == null || !mounted) return;
    setState(() {
      _lines.add(
        PurchaseLineFields(
          variantId: option.variant.id,
          title: _title(option.product.name, option.variant.name),
          sku: option.variant.sku,
          unit: option.unit,
          taxProfile: option.taxProfile ?? TaxProfile.iva16,
        ),
      );
    });
  }

  void _removeLine(int index) {
    final line = _lines[index];
    setState(() => _lines.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
  }

  /// Cálculo en vivo; `null` sin partidas o con alguna incompleta.
  PurchaseCalc? _calc() {
    if (_lines.isEmpty || _lines.any((l) => !l.isComplete)) return null;
    return calculatePurchase([
      for (final (i, l) in _lines.indexed) l.input(i + 1),
    ]);
  }

  String? get _due => receiptDueDate(
    terms: _terms,
    creditDays: _creditDays.text,
    invoiceDate: _invoiceDate,
    receivedOn: localDate(DateTime.now()),
  );

  ReceiptTermsDraft _receiptTerms() => ReceiptTermsDraft(
    invoiceFolio: _invoiceFolio.text,
    invoiceDate: _invoiceDate,
    paymentTerms: _terms,
    creditDays: _terms == PaymentTerms.credit
        ? int.tryParse(_creditDays.text.trim())
        : null,
  );

  /// Valida todo; con un problema avisa y devuelve `null`.
  PurchaseCalcOk? _check() {
    final messenger = ScaffoldMessenger.of(context);
    final valid = _formKey.currentState!.validate();
    String? problem;
    if (_supplier == null) {
      problem = 'Elige un proveedor';
    } else if (_lines.isEmpty) {
      problem = 'Agrega al menos una partida';
    } else if (_direct &&
        _terms == PaymentTerms.credit &&
        creditDaysInputProblem(_creditDays.text) != null) {
      problem = 'Revisa los días de crédito';
    }
    final calc = _calc();
    if (problem == null && calc is PurchaseCalcFailed) problem = calc.message;
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
      return null;
    }
    if (!valid || calc is! PurchaseCalcOk || _warehouseId == null) return null;
    return calc;
  }

  void _showFailure(PurchaseFailure failure) {
    final line = failure.line;
    setState(() {
      _saving = false;
      if (line != null && line >= 1 && line <= _lines.length) {
        _lines[line - 1].apiError = failure.message;
        _error = null;
      } else {
        _error = failure.message;
      }
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(failure.message)));
  }

  void _clearErrors() {
    _error = null;
    for (final line in _lines) {
      line.apiError = null;
    }
  }

  Future<void> _save() async {
    if (_check() == null) return;
    final draft = PurchaseDraft(
      supplierId: _supplier!.id,
      warehouseId: _warehouseId!,
      notes: _notes.text,
      expectedDate: _expectedDate,
      items: [for (final l in _lines) l.toDraft()],
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _clearErrors();
    });
    try {
      final api = ref.read(purchasesApiProvider);
      if (_editing) {
        await api.update(widget.purchaseOrderId!, draft);
        messenger.showSnackBar(
          const SnackBar(content: Text('Orden de compra guardada')),
        );
        navigator.pop(true);
      } else {
        final saved = await api.create(draft);
        messenger.showSnackBar(
          SnackBar(content: Text('Orden ${saved.folio} creada')),
        );
        navigator.pop(saved.id);
      }
    } catch (e) {
      if (!mounted) return;
      _showFailure(PurchaseFailure.from(e));
    }
  }

  Future<void> _registerDirect() async {
    final calc = _check();
    if (calc == null) return;
    // El cuerpo se arma antes de abrir el diálogo: un reintento manda lo
    // mismo con la misma clave (design de compras §15.4).
    final draft = DirectReceiptDraft(
      supplierId: _supplier!.id,
      warehouseId: _warehouseId!,
      notes: _notes.text,
      items: [for (final l in _lines) l.toDraft()],
      terms: _receiptTerms(),
    );
    final folio = _invoiceFolio.text.trim();
    final invoiceDate = _invoiceDate;
    final due = _due;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final api = ref.read(purchasesApiProvider);
    setState(_clearErrors);
    final outcome = await ConfirmOperationDialog.show<ReceiptOperationResult>(
      context,
      title: 'Registrar recepción directa',
      summary: Column(
        key: const Key('direct-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Proveedor: ${_supplier!.name}'),
          Text(
            '${_lines.length} '
            '${_lines.length == 1 ? 'partida' : 'partidas'} · Total '
            '${formatMxn(calc.total)}',
          ),
          Text(
            folio.isEmpty
                ? 'Sin factura'
                : 'Factura $folio'
                      '${invoiceDate == null ? '' : ' del ${formatDayText(invoiceDate)}'}',
          ),
          Text(
            _terms == PaymentTerms.cash
                ? 'Contado'
                : 'Crédito ${_creditDays.text.trim()} días'
                      '${due == null ? '' : ' · vence ${formatDayText(due)}'}',
          ),
          const Text('Las existencias entran al almacén al confirmar.'),
        ],
      ),
      confirmLabel: 'Registrar',
      failureFrom: PurchaseFailure.from,
      run: (key) => api.receiveDirect(draft, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded(:final result):
        messenger.showSnackBar(
          SnackBar(
            content: Text('Recepción ${result.receiptFolio} registrada'),
          ),
        );
        navigator.pop(result.document.id);
      case OperationFailed(:final failure):
        _showFailure(failure as PurchaseFailure);
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String title;
    if (_direct) {
      title = 'Recepción directa';
    } else {
      title = _editing ? 'Editar orden de compra' : 'Nueva orden de compra';
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(child: Text(_loadError!, textAlign: TextAlign.center))
          : _buildForm(),
    );
  }

  Widget _buildForm() {
    final colors = Theme.of(context).colorScheme;
    final supplier = _supplier;
    final calc = _calc();
    final lineCalcs = calc is PurchaseCalcOk ? calc.lines : null;
    final expected = _expectedDate;
    final error = _error;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            key: const Key('purchase-supplier'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storefront_outlined),
            title: Text(supplier?.name ?? 'Elige un proveedor'),
            subtitle: supplier == null
                ? null
                : Text(creditDaysText(supplier.creditDays)),
            trailing: TextButton(
              onPressed: _saving ? null : _pickSupplier,
              child: Text(supplier == null ? 'Elegir' : 'Cambiar'),
            ),
            onTap: _saving ? null : _pickSupplier,
          ),
          WarehouseDropdown(
            key: const Key('purchase-warehouse'),
            label: 'Almacén destino',
            value: _warehouseId,
            branchId: _branchId,
            enabled: !_saving,
            onChanged: (id) => setState(() => _warehouseId = id),
          ),
          const SizedBox(height: 12),
          if (!_direct)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('purchase-expected-date'),
                  onPressed: _saving ? null : _pickExpectedDate,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    expected == null
                        ? 'Fecha esperada (opcional)'
                        : 'Se espera el ${formatDayText(expected)}',
                  ),
                ),
                if (expected != null)
                  IconButton(
                    tooltip: 'Quitar fecha esperada',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _expectedDate = null),
                  ),
              ],
            ),
          TextFormField(
            key: const Key('purchase-notes'),
            controller: _notes,
            enabled: !_saving,
            maxLength: purchaseNotesMax,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Notas (opcional)'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Partidas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                key: const Key('purchase-add-line'),
                onPressed: _saving || _lines.length >= maxPurchaseLines
                    ? null
                    : _addLine,
                icon: const Icon(Icons.add),
                label: const Text('Agregar partida'),
              ),
            ],
          ),
          if (_lines.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Sin partidas'),
            ),
          for (final (index, line) in _lines.indexed)
            PurchaseLineEditor(
              key: ObjectKey(line),
              index: index,
              fields: line,
              enabled: !_saving,
              calc: lineCalcs?[index],
              error:
                  line.apiError ??
                  (calc is PurchaseCalcFailed && calc.line == index + 1
                      ? calc.message
                      : null),
              onChanged: () => setState(() {}),
              onRemove: () => _removeLine(index),
            ),
          const SizedBox(height: 12),
          if (calc is PurchaseCalcOk)
            PurchaseTotalsView.fromCalc(calc)
          else if (calc is PurchaseCalcFailed && calc.line == null)
            Text(
              calc.message,
              key: const Key('purchase-totals-error'),
              style: TextStyle(color: colors.error),
            )
          else if (_lines.isNotEmpty && calc == null)
            const Text(
              'Captura cantidad y costo de cada partida para ver los totales',
              key: Key('purchase-totals-pending'),
            ),
          if (_direct) ...[
            const SizedBox(height: 16),
            Text('Factura', style: Theme.of(context).textTheme.titleMedium),
            InvoiceFields(
              folio: _invoiceFolio,
              date: _invoiceDate,
              enabled: !_saving,
              onDateChanged: (d) => setState(() => _invoiceDate = d),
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
              enabled: !_saving,
              onTermsChanged: (t) => setState(() {
                _terms = t;
                if (t == PaymentTerms.credit &&
                    _creditDays.text.trim().isEmpty) {
                  final days = supplier?.creditDays ?? 0;
                  if (days > 0) _creditDays.text = '$days';
                }
              }),
              onChanged: () => setState(() {}),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error,
              key: const Key('purchase-form-error'),
              style: TextStyle(color: colors.error),
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: _direct
                ? FilledButton(
                    key: const Key('purchase-direct-submit'),
                    onPressed: _saving ? null : _registerDirect,
                    child: const Text('Registrar recepción'),
                  )
                : FilledButton(
                    key: const Key('purchase-save'),
                    onPressed: _saving ? null : _save,
                    child: const Text('Guardar'),
                  ),
          ),
        ],
      ),
    );
  }
}
