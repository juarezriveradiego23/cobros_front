/// Expresiones regulares y límites del catálogo; los mismos que valida la
/// API (`products.dto.ts`, `taxonomy.dto.ts`, `domain/limits.ts`). Dart puro.
library;

/// SKU de una variante.
final RegExp skuPattern = RegExp(r'^[A-Za-z0-9._-]{1,40}$');

/// Código de barras que se captura.
final RegExp barcodePattern = RegExp(r'^[A-Za-z0-9.-]{4,32}$');

/// Código que acepta la búsqueda `GET /products/by-barcode/:code`.
final RegExp lookupBarcodePattern = RegExp(r'^[A-Za-z0-9.-]{1,32}$');

/// Clave de producto o servicio del SAT.
final RegExp satProductKeyPattern = RegExp(r'^[0-9]{8}$');

/// Clave de unidad del SAT (se guarda en mayúsculas).
final RegExp satUnitKeyPattern = RegExp(r'^[A-Z0-9]{1,3}$');

/// Código de unidad (se guarda en minúsculas; no se edita).
final RegExp unitCodePattern = RegExp(r'^[a-z0-9_-]{1,16}$');

const int maxVariants = 50;
const int maxBarcodes = 10;
const int maxImages = 10;
const int maxAttributes = 5;

const int productNameMax = 120;
const int descriptionMax = 1000;
const int variantNameMax = 80;
const int attributeMax = 40;
const int taxonomyNameMax = 60;
const int unitNameMax = 40;
const int unitSymbolMax = 10;
const int searchMax = 60;

/// Tamaño máximo de imagen que acepta la API (`IMAGE_MAX_BYTES`).
const int imageMaxBytes = 5 * 1024 * 1024;

/// Mensajes de validación compartidos por los formularios.
const String skuRuleMessage =
    'De 1 a 40 letras, números, puntos, guiones o guiones bajos';
const String barcodeRuleMessage = 'De 4 a 32 letras, números, puntos o guiones';
const String satProductKeyRuleMessage = '8 dígitos';
const String satUnitKeyRuleMessage = 'De 1 a 3 letras mayúsculas o números';
