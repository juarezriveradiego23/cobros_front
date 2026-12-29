/// Ticket por WhatsApp con un enlace `wa.me` (design §16.9). Por enlace solo
/// se envía el texto; el PDF se manda con Compartir. Dart puro.
library;

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';

/// Partidas que caben en el mensaje; el resto se resume.
const int whatsappMaxLines = 30;

const String whatsappPhoneError =
    'Escribe 10 dígitos o el número con lada de país';

/// Aclaración del diálogo de WhatsApp.
const String whatsappLinkNotice =
    'Por enlace solo se envía el texto. Para enviar el PDF usa Compartir.';

final RegExp _phoneSeparators = RegExp(r'[\s\-().+]');
final RegExp _digits = RegExp(r'^[0-9]+$');

/// Número para `wa.me`: quita espacios, guiones, paréntesis, puntos y `+`;
/// vacío → sin número (`phone` `null`, el usuario elige el contacto); 10
/// dígitos → `52` + número; 11 a 15 dígitos → tal cual; si no, [error].
({String? phone, String? error}) normalizePhone(String input) {
  final digits = input.replaceAll(_phoneSeparators, '');
  if (digits.isEmpty) return (phone: null, error: null);
  if (!_digits.hasMatch(digits)) {
    return (phone: null, error: whatsappPhoneError);
  }
  if (digits.length == 10) return (phone: '52$digits', error: null);
  if (digits.length >= 11 && digits.length <= 15) {
    return (phone: digits, error: null);
  }
  return (phone: null, error: whatsappPhoneError);
}

/// `https://wa.me/<phone>?text=<texto codificado>`.
Uri whatsappUri(String? phone, String text) =>
    Uri.parse('https://wa.me/${phone ?? ''}?text=${Uri.encodeComponent(text)}');

/// Texto del ticket de [sale] para WhatsApp.
String whatsappTicketText(SaleDetail sale) {
  final lines = sale.lines;
  final shown = lines.take(whatsappMaxLines);
  final hasCash = sale.payments.any((p) => p.method == PaymentMethod.cash);
  final payments = [
    for (final p in sale.payments) '${p.methodName}: ${formatMxn(p.tendered)}',
    if (hasCash) 'Cambio: ${formatMxn(sale.changeAmount)}',
  ];
  return [
    sale.ticket.tradeName,
    if (sale.isCancelled) 'CANCELADA',
    'Ticket ${sale.folio} · ${formatTicketDate(sale.createdAt)}',
    for (final line in shown)
      '${saleLineLabel(line)} — ${formatMxn(line.totalAmount)}',
    if (lines.length > whatsappMaxLines)
      '… y ${lines.length - whatsappMaxLines} partidas más',
    'Total: ${formatMxn(sale.total)}',
    payments.join(' · '),
    nonFiscalLegend,
  ].join('\n');
}
