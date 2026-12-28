import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/inventory/domain/inventory_failure.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';
import 'package:cobros_front/features/inventory/domain/transfer_models.dart';
import 'package:cobros_front/features/inventory/presentation/inventory_providers.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/confirm_operation_dialog.dart';
import 'package:cobros_front/features/inventory/presentation/widgets/quantity_field.dart';

/// Recepción de una transferencia enviada (`/inventory/transfers/:id/receive`):
/// una fila por partida precargada con la enviada, faltante en vivo y
/// "Confirmar recepción" deshabilitado mientras haya errores. Cierra con
/// `true` al recibir.
class ReceiveTransferPage extends ConsumerStatefulWidget {
  const ReceiveTransferPage({super.key, required this.transferId});

  final String transferId;

  @override
  ConsumerState<ReceiveTransferPage> createState() =>
      _ReceiveTransferPageState();
}

class _ReceiveTransferPageState extends ConsumerState<ReceiveTransferPage> {
  TransferDetail? _transfer;
  final Map<String, TextEditingController> _received = {};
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
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final t = await ref.read(transfersApiProvider).get(widget.transferId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (t.status != TransferStatus.sent) {
          _loadError = 'Solo se puede recibir una transferencia enviada.';
          return;
        }
        _transfer = t;
        for (final item in t.items) {
          _received[item.id] = TextEditingController(
            text: quantityToInput(item.quantity, item.unit.precision),
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = AuthFailure.from(e).message;
      });
    }
  }

  /// Error de la fila: formato/precisión o recibida mayor que la enviada.
  String? _problem(TransferItem item) {
    final text = _received[item.id]!.text;
    final format = quantityProblem(text, item.unit.precision, allowZero: true);
    if (format != null) return format;
    if (Decimal.parse(text.trim()) > item.quantity) {
      return 'No puede pasar de la enviada '
          '(${item.unit.format(item.quantity)})';
    }
    return null;
  }

  Decimal? _receivedOf(TransferItem item) => parseQuantityInput(
    _received[item.id]!.text,
    item.unit.precision,
    allowZero: true,
  );

  Future<void> _confirm(TransferDetail t) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final lines = [
      for (final item in t.items)
        ReceiveLine(
          itemId: item.id,
          receivedQuantity: _receivedOf(item)!,
          precision: item.unit.precision,
        ),
    ];
    final shortages = [
      for (final item in t.items)
        if (_receivedOf(item)! < item.quantity)
          (item, item.quantity - _receivedOf(item)!),
    ];
    final api = ref.read(transfersApiProvider);
    final outcome = await ConfirmOperationDialog.show(
      context,
      title: 'Recibir ${t.folio}',
      summary: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${t.items.length} '
            '${t.items.length == 1 ? 'partida' : 'partidas'} · '
            '${shortages.length} con faltante',
            key: const Key('receive-summary'),
          ),
          for (final (item, shortage) in shortages)
            Text(
              'Partida ${item.line} (${item.variant.sku}): faltante '
              '${item.unit.format(shortage)}',
            ),
        ],
      ),
      confirmLabel: 'Recibir',
      run: (key) => api.receive(t.id, lines, idempotencyKey: key),
    );
    if (!mounted) return;
    switch (outcome) {
      case OperationSucceeded():
        messenger.showSnackBar(
          SnackBar(content: Text('Transferencia ${t.folio} recibida')),
        );
        ref.invalidate(transferDetailProvider(t.id));
        navigator.pop(true);
      case OperationFailed(:final failure):
        setState(() => _failure = failure);
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
      case OperationCancelled():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _transfer;
    return Scaffold(
      appBar: AppBar(title: const Text('Recibir transferencia')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : t == null
          ? Center(child: Text(_loadError ?? '', textAlign: TextAlign.center))
          : _buildForm(t),
    );
  }

  Widget _buildForm(TransferDetail t) {
    final colors = Theme.of(context).colorScheme;
    final hasErrors = t.items.any((i) => _problem(i) != null);
    final failure = _failure;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.folio, style: Theme.of(context).textTheme.headlineSmall),
        Text('${t.source.label} → ${t.destination.label}'),
        const SizedBox(height: 16),
        for (final item in t.items)
          Card(
            key: Key('receive-item-${item.line}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${item.line}. ${item.product.name} · '
                    '${item.variant.name} (${item.variant.sku})',
                  ),
                  Text('Enviada ${item.unit.format(item.quantity)}'),
                  QuantityField(
                    key: Key('receive-${item.line}-quantity'),
                    controller: _received[item.id]!,
                    precision: item.unit.precision,
                    symbol: item.unit.symbol,
                    label: 'Recibida',
                    allowZero: true,
                    errorText: _problem(item),
                    onChanged: (_) => setState(() {}),
                  ),
                  Text(
                    _shortageText(item),
                    key: Key('receive-${item.line}-shortage'),
                  ),
                  if (failure != null && failure.line == item.line)
                    Text(
                      failure.message,
                      style: TextStyle(color: colors.error),
                    ),
                ],
              ),
            ),
          ),
        if (failure != null && failure.line == null)
          Text(failure.message, style: TextStyle(color: colors.error)),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('receive-confirm'),
            onPressed: hasErrors ? null : () => _confirm(t),
            child: const Text('Confirmar recepción'),
          ),
        ),
      ],
    );
  }

  String _shortageText(TransferItem item) {
    final received = _receivedOf(item);
    if (received == null || received > item.quantity) return 'Faltante —';
    return 'Faltante ${item.unit.format(item.quantity - received)}';
  }
}
