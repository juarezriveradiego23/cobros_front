/// Tipo de cliente frente a la API de autenticación.
///
/// `web` manda la cabecera [clientHeader] y recibe el refresh en una cookie
/// HttpOnly; `native` lo recibe en el cuerpo y lo guarda cifrado.
enum ClientKind { native, web }

/// Cabecera que marca al cliente web (también es la defensa anti-CSRF).
const String clientHeader = 'X-Cobros-Client';

/// Valor de [clientHeader] para Flutter web.
const String webClientValue = 'web';
