/// Reglas de captura de proveedores: el RFC (RN-36, port de
/// `cobros_api/src/modules/purchases/domain/rfc.ts` con los mismos mensajes),
/// teléfono, correo y los límites de `suppliers.dto.ts`. Dart puro; la API
/// sigue siendo la fuente de verdad.
library;

/// Persona moral 12 caracteres, persona física 13 (misma expresión que la
/// CHECK `suppliers_rfc_check`).
final RegExp rfcPattern = RegExp(r'^[A-ZÑ&]{3,4}[0-9]{6}[A-Z0-9]{2}[0-9A]$');

const String rfcFormatMessage =
    'El RFC debe tener 12 caracteres (persona moral) o 13 (persona física) '
    'con el formato del SAT';
const String rfcDateMessage =
    'La fecha del RFC (AAMMDD) no es una fecha válida';

/// Como `PHONE_PATTERN` de `suppliers.dto.ts` (`suppliers_phone_check`).
final RegExp supplierPhonePattern = RegExp(r'^[0-9 +()-]{1,20}$');

const String phoneRuleMessage =
    'De 1 a 20 dígitos, espacios, +, paréntesis o guiones';
const String emailRuleMessage = 'Escribe un correo válido';

/// Revisión mínima del correo; la API aplica `IsEmail`.
final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

const int legalNameMax = 150;
const int tradeNameMax = 100;
const int supplierEmailMax = 254;
const int supplierAddressMax = 300;
const int supplierNotesMax = 1000;
const int contactNameMax = 100;
const int contactJobTitleMax = 60;
const int creditDaysMax = 365;
const int maxSupplierContacts = 10;
const int supplierSearchMax = 100;

/// Recorta y pasa a mayúsculas (la ñ queda Ñ).
String normalizeRfc(String value) => value.trim().toUpperCase();

const List<int> _daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

/// Mensaje del problema de un RFC ya normalizado, o `null` si es válido. El
/// 29 de febrero solo vale con `AA % 4 = 0` (año de 2 dígitos).
String? rfcProblem(String rfc) {
  if (!rfcPattern.hasMatch(rfc)) return rfcFormatMessage;
  // Letras (3 o 4), AAMMDD y los 3 de la homoclave. Ñ es una sola unidad
  // UTF-16, así que `length` cuenta caracteres.
  final date = rfc.substring(rfc.length - 9, rfc.length - 3);
  final year = int.parse(date.substring(0, 2));
  final month = int.parse(date.substring(2, 4));
  final day = int.parse(date.substring(4, 6));
  if (month < 1 || month > 12) return rfcDateMessage;
  final maxDay = month == 2 && year % 4 == 0 ? 29 : _daysInMonth[month - 1];
  return day >= 1 && day <= maxDay ? null : rfcDateMessage;
}

/// Problema de un teléfono opcional (vacío es válido).
String? phoneProblem(String value) {
  final phone = value.trim();
  if (phone.isEmpty) return null;
  return supplierPhonePattern.hasMatch(phone) ? null : phoneRuleMessage;
}

/// Problema de un correo opcional (vacío es válido).
String? emailProblem(String value) {
  final email = value.trim();
  if (email.isEmpty) return null;
  if (email.length > supplierEmailMax) {
    return 'El correo admite hasta $supplierEmailMax caracteres';
  }
  return _emailPattern.hasMatch(email) ? null : emailRuleMessage;
}
