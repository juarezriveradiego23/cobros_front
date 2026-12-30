/// Condiciones de las rutas y botones de compras con varios permisos
/// (design de compras §15.6). Las usan `authRedirect` y las pantallas, así
/// que un botón nunca se ve si su ruta redirige. Dart puro.
library;

/// Crear o editar un borrador: `purchases.create`, `inventory.read_costs` e
/// `inventory.read`.
bool canEditPurchaseDraft(Set<String> permissions) =>
    permissions.contains('purchases.create') &&
    permissions.contains('inventory.read_costs') &&
    permissions.contains('inventory.read');

/// Recepción directa: `purchases.receive_direct`, `inventory.read_costs` e
/// `inventory.read`.
bool canReceiveDirect(Set<String> permissions) =>
    permissions.contains('purchases.receive_direct') &&
    permissions.contains('inventory.read_costs') &&
    permissions.contains('inventory.read');
