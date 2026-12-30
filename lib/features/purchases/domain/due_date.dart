/// Fechas de día de compras (design de compras §9): `YYYY-MM-DD` local y el
/// vencimiento de una recepción a crédito (RN-29), igual que
/// `cobros_api/src/modules/purchases/domain/business-date.ts`. Dart puro.
library;

final RegExp _ymd = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

String _pad(int value, int width) => value.toString().padLeft(width, '0');

String _format(DateTime date) =>
    '${_pad(date.year, 4)}-${_pad(date.month, 2)}-${_pad(date.day, 2)}';

/// `YYYY-MM-DD` de [now] en la zona del dispositivo (el `asOf` de los
/// filtros de vencimiento y la fecha de hoy de la factura).
String localDate(DateTime now) => _format(now.toLocal());

/// [ymd] + [days] días naturales (en UTC: sin horario de verano).
String addDays(String ymd, int days) {
  final match = _ymd.firstMatch(ymd);
  if (match == null) {
    throw ArgumentError('addDays: fecha inválida ($ymd)');
  }
  final date = DateTime.utc(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!) + days,
  );
  return _format(date);
}

/// Vencimiento: fecha de la factura o, si no hay, de la recepción, más los
/// días de crédito.
String dueDate({
  required String? invoiceDate,
  required String receivedOn,
  required int creditDays,
}) => addDays(invoiceDate ?? receivedOn, creditDays);
