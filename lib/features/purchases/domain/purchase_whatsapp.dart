/// Orden de compra por WhatsApp (design de compras §15.5): el texto para
/// `whatsappUri` y los teléfonos sugeridos del proveedor. Se arma solo con el
/// [PurchaseOrderDetail] que la API devolvió al usuario (AC-014). Dart puro.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/sales/domain/whatsapp_message.dart';

/// Texto de la orden [detail]: encabezado, una línea por partida (las
/// primeras [whatsappMaxLines] y "… y N partidas más") y los totales.
String whatsappPurchaseOrderText(PurchaseOrderDetail detail) {
  final items = detail.items;
  final mark = purchaseOrderMark(detail.status);
  final totals = detail.totals;
  final notes = detail.notes?.trim();
  String amount(Decimal? value) => value == null ? '—' : formatMxn(value);
  return [
    detail.header.tradeName,
    'Orden de compra ${detail.folio}${mark == null ? '' : ' · $mark'}',
    'Fecha: ${formatPurchaseDate(detail.createdAt)}',
    'Proveedor: ${detail.supplier.legalName}',
    for (final item in items.take(whatsappMaxLines))
      '${item.unit.format(item.quantity)} ${item.description} — '
          '${amount(item.netAmount)}',
    if (items.length > whatsappMaxLines)
      '… y ${items.length - whatsappMaxLines} partidas más',
    if (totals != null) ...[
      'Subtotal: ${formatMxn(totals.subtotal)}',
      if (totals.discountTotal > Decimal.zero)
        'Descuento: -${formatMxn(totals.discountTotal)}',
      'IVA: ${formatMxn(totals.taxTotal)}',
      'Total: ${formatMxn(totals.total)}',
    ],
    if (notes != null && notes.isNotEmpty) 'Notas: $notes',
  ].join('\n');
}

/// Teléfonos sugeridos para enviar la orden: el del proveedor y el de cada
/// contacto que tenga, en el orden de captura (`position`, R4).
List<({String label, String phone})> purchaseOrderPhones(
  PurchaseOrderDetail detail,
) {
  final supplier = detail.supplier;
  final phone = supplier.phone?.trim();
  return [
    if (phone != null && phone.isNotEmpty) (label: 'Proveedor', phone: phone),
    for (final contact in supplier.contacts)
      if (contact.phone?.trim() case final phone? when phone.isNotEmpty)
        (label: contact.name, phone: phone),
  ];
}
