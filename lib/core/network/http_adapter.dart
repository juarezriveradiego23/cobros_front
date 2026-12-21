/// `configureHttpAdapter(Dio)`: en web activa `withCredentials` para que el
/// navegador mande y guarde la cookie HttpOnly del refresh; en nativo no hace
/// nada.
library;

export 'http_adapter_stub.dart'
    if (dart.library.js_interop) 'http_adapter_web.dart';
