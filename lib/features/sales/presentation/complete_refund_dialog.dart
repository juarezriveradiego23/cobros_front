import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

/// Lo capturado para completar un reembolso.
typedef RefundCompletion = ({
  RefundMethod method,
  String? reference,
  String? notes,
});

/// Referencia del pago original del reembolso, completa (la ve quien tiene
/// `payments.refund`): `Referencia del pago: SPEI 0042` o `Sin referencia`.
String paymentReferenceText(RefundRow refund) {
  final reference = refund.paymentReference?.trim();
  return reference == null || reference.isEmpty
      ? 'Sin referencia'
      : 'Referencia del pago: $reference';
}

/// Captura cómo se devolvió un reembolso: transferencia de regreso (clave de
/// rastreo obligatoria, hasta 64) o efectivo (referencia opcional), y una
/// nota opcional (hasta 500). Cierra con [RefundCompletion]; el envío lo hace
/// `ConfirmOperationDialog` con su propia clave.
class CompleteRefundDialog extends StatefulWidget {
  const CompleteRefundDialog({super.key, required this.refund});

  static const int referenceMax = 64;
  static const int notesMax = 500;

  final RefundRow refund;

  static Future<RefundCompletion?> show(
    BuildContext context, {
    required RefundRow refund,
  }) => showDialog<RefundCompletion>(
    context: context,
    builder: (_) => CompleteRefundDialog(refund: refund),
  );

  @override
  State<CompleteRefundDialog> createState() => _CompleteRefundDialogState();
}

class _CompleteRefundDialogState extends State<CompleteRefundDialog> {
  RefundMethod _method = RefundMethod.transfer;
  final _reference = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reference = _reference.text.trim();
    final notes = _notes.text.trim();
    final referenceOk =
        reference.length <= CompleteRefundDialog.referenceMax &&
        (_method == RefundMethod.cash || reference.isNotEmpty);
    final ready = referenceOk && notes.length <= CompleteRefundDialog.notesMax;
    final refund = widget.refund;
    return AlertDialog(
      title: Text('Completar reembolso ${refund.folio}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Devolver ${formatMxn(refund.amount)}'),
              Text(
                paymentReferenceText(refund),
                key: const Key('refund-payment-reference'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<RefundMethod>(
                key: const Key('refund-method'),
                segments: [
                  for (final m in RefundMethod.values)
                    ButtonSegment(
                      value: m,
                      label: Text(m.label, key: Key('refund-method-${m.name}')),
                    ),
                ],
                selected: {_method},
                onSelectionChanged: (value) =>
                    setState(() => _method = value.single),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('refund-reference'),
                controller: _reference,
                maxLength: CompleteRefundDialog.referenceMax,
                decoration: InputDecoration(
                  labelText: _method == RefundMethod.transfer
                      ? 'Clave de rastreo'
                      : 'Referencia (opcional)',
                  helperText: _method == RefundMethod.cash
                      ? 'No mueve la caja: si sale de una caja abierta, '
                            'registra un retiro'
                      : null,
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              TextField(
                key: const Key('refund-notes'),
                controller: _notes,
                maxLength: CompleteRefundDialog.notesMax,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'Nota (opcional)'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('refund-complete-next'),
          onPressed: ready
              ? () => Navigator.of(context).pop((
                  method: _method,
                  reference: reference.isEmpty ? null : reference,
                  notes: notes.isEmpty ? null : notes,
                ))
              : null,
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}

/// Motivo de "No procede" (1 a 200). Cierra con el motivo sin espacios a
/// los lados.
class RejectRefundDialog extends StatefulWidget {
  const RejectRefundDialog({super.key});

  static const int reasonMax = 200;

  @override
  State<RejectRefundDialog> createState() => _RejectRefundDialogState();
}

class _RejectRefundDialogState extends State<RejectRefundDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason.text.trim();
    return AlertDialog(
      title: const Text('¿Por qué no procede?'),
      content: SizedBox(
        width: 380,
        child: TextField(
          key: const Key('refund-reject-reason'),
          controller: _reason,
          autofocus: true,
          maxLength: RejectRefundDialog.reasonMax,
          decoration: const InputDecoration(labelText: 'Motivo'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('refund-reject-next'),
          onPressed:
              reason.isEmpty || reason.length > RejectRefundDialog.reasonMax
              ? null
              : () => Navigator.of(context).pop(reason),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}
