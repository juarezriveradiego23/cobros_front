# cobros_front

Cliente Flutter de la plataforma integral comercial (cobros). Corre en web,
Android, Linux y Windows (iOS/macOS se compilan solo desde macOS). El backend
vive en el repositorio hermano `cobros_api` (NestJS).

Incluye inicio de sesión con usuario y PIN de 6 dígitos, cambio obligatorio
de PIN, un inicio provisional, la administración de usuarios (según
permisos), la base de datos local (Drift) y una pantalla de diagnóstico
("Estado del sistema") que consulta `GET /api/v1/health` del backend.

## Requisitos

| Herramienta | Versión / nota |
| --- | --- |
| Flutter | 3.50.3 (canal stable), incluye Dart 3.14.3 |
| Chrome | para `flutter run -d chrome` |
| Android SDK | Android Studio + *Android SDK Command-line Tools* + licencias aceptadas (`flutter doctor --android-licenses`) |
| Linux (desktop) | `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev` (libsecret lo usa `flutter_secure_storage`) |
| Windows (desktop) | Visual Studio 2022 con la carga de trabajo "Desarrollo para el escritorio con C++" |

Verifica con `flutter doctor -v`.

## Estructura

```
lib/
  app/            # arranque: config (dart-define), router (go_router), theme
  core/
    database/     # Drift: AppDatabase (+ .g.dart generado y versionado)
    network/      # Dio, AuthInterceptor (renovación única ante 401), ApiError
    security/     # tokens: refresh en flutter_secure_storage, access en memoria
    sync/         # cola de sincronización offline (pendiente)
  features/
    auth/         # login, cambio de PIN, inicio, sesión (data / domain / presentation)
    catalog/      # productos, variantes, precios con IVA, códigos, imágenes,
                  # categorías, marcas y unidades (data / domain / presentation)
    health/       # estado del sistema
    inventory/    # existencias, kardex, ajustes, transferencias y almacenes
    users/        # administración de usuarios
  shared/         # widgets, models, extensions comunes
assets/images/    # recursos (declararlos en pubspec.yaml cuando existan)
config/           # archivos para --dart-define-from-file
integration_test/ # pruebas en dispositivo
test/             # pruebas unitarias y de widgets
tool/             # utilidades de línea de comandos
web/              # incluye sqlite3.wasm y drift_worker.js para Drift en web
```

Estado: Riverpod 3 (sin generación de código). Navegación: go_router.
UI: `package:material_ui/material_ui.dart` (Material 3). Desde Flutter 3.47,
Material se distribuye como el paquete `material_ui` y
`package:flutter/material.dart` está marcado como obsoleto; no lo importes.

## Primeros pasos

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # solo si cambias tablas de Drift
flutter analyze
flutter test
```

Los archivos `*.g.dart` generados se versionan, así un clon nuevo compila sin
correr `build_runner`. Si modificas tablas en `lib/core/database/`, vuelve a
generar y haz commit del `.g.dart`.

## Configuración (`--dart-define-from-file`)

La URL del backend y el código de organización se inyectan en compilación:

| Archivo | `API_BASE_URL` | `ORGANIZATION_CODE` | Uso |
| --- | --- | --- | --- |
| `config/dev.json` | `http://localhost:3000` | `demo` | web, Linux, Windows |
| `config/android-emulator.json` | `http://10.0.2.2:3000` | `demo` | emulador de Android (10.0.2.2 es el `localhost` de la PC) |

`IMAGE_MAX_MB` (opcional, 5 por defecto) es el máximo de imagen que muestra la
ayuda de la galería; debe coincidir con `IMAGE_MAX_BYTES` de la API. El error
de imagen demasiado grande muestra el máximo que manda la API.

`ORGANIZATION_CODE` es solo el valor inicial del login. El último código con
el que se inició sesión se guarda en el equipo (Drift, `device_config`) y
tiene prioridad; se cambia con "Organización: demo · Cambiar".

Para valores personales crea `config/<nombre>.local.json` (ignorado por git),
por ejemplo con la IP de tu PC en la red para probar en un teléfono físico.

Las builds debug de Android permiten HTTP sin TLS
(`android/app/src/debug/AndroidManifest.xml`); release exige HTTPS.

## Ejecutar

Primero levanta el backend (`cobros_api`, puerto 3000).

```bash
# Web (el backend permite CORS desde localhost en desarrollo)
flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json

# Linux
flutter run -d linux --dart-define-from-file=config/dev.json

# Windows
flutter run -d windows --dart-define-from-file=config/dev.json

# Emulador de Android
flutter run -d emulator-5554 --dart-define-from-file=config/android-emulator.json
```

## Iniciar sesión

El seed de `cobros_api` (`npm run db:seed`) crea la organización `demo` con el
usuario `admin` y el PIN de `SEED_ADMIN_PIN` de su `.env` (en `.env.example`:
`246810`). En el primer inicio la app pide cambiar ese PIN.

- El cambio de PIN tiene 3 pasos, indicados en pantalla ("Paso 1 de 3"):
  1. el PIN actual, es decir, el PIN con el que se inició sesión (en el primer
     inicio, el temporal que dio el administrador);
  2. el PIN nuevo;
  3. la confirmación del PIN nuevo.

  "Atrás" regresa al paso anterior. Si el PIN actual no es correcto, la app
  vuelve al paso 1 y avisa que el PIN nuevo no se guardó.
- Con un usuario o PIN incorrecto el login solo dice "Usuario o PIN
  incorrectos." (no indica cuántos intentos quedan). El aviso de bloqueo solo
  aparece cuando la cuenta ya está bloqueada.

- El PIN se captura con el teclado en pantalla o con el teclado físico. Los
  dígitos van al campo Usuario mientras tiene el foco; Enter pasa al PIN.
- Tras 5 intentos fallidos la cuenta se bloquea 15 minutos. Un administrador
  puede restablecer el PIN desde Usuarios → detalle → "Restablecer PIN"; el
  usuario debe cambiarlo al entrar.
- En nativo el refresh token se guarda cifrado (`flutter_secure_storage`); en
  web vive en una cookie HttpOnly que Dart no lee. El access token solo vive
  en memoria.

**Web: usa una sola pestaña.** La cookie del refresh la comparten todas las
pestañas. Si dos pestañas renuevan la sesión a la vez, la API lo toma como
reutilización del token: cierra la sesión en ambas y deja un aviso
`auth.refresh_token_reused` en la auditoría.

## Validación web en Chrome

1. Arranca la API (`npm run start:dev` en `cobros_api`) y luego
   `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json`.
2. Inicia sesión. En DevTools → Application → Cookies → `http://localhost:3000`
   debe aparecer `__Secure-cobros_rt` con HttpOnly, Secure y SameSite Strict.
3. Si la cookie no aparece (algún navegador no guarda cookies `Secure` desde
   `http://localhost`), arranca la API con `AUTH_COOKIE_SECURE=false` en su
   `.env`. La cookie se llamará `cobros_rt` y no llevará `Secure`.
4. Recargar la página debe mantener la sesión (refresh por cookie).
5. En Network, `refresh` lleva `X-Cobros-Client: web` y la respuesta no trae
   `refreshToken`.
6. Cerrar sesión borra la cookie.
7. Usa una sola pestaña: dos pestañas que renuevan a la vez cierran la sesión.

## Comprobar el backend desde la terminal

Sin abrir la app:

```bash
dart run tool/check_health.dart                       # http://localhost:3000
dart run tool/check_health.dart http://127.0.0.1:3000
```

Sale con código 0 si el backend responde `ok` y 1 en otro caso.

## Builds

```bash
flutter build web   --dart-define-from-file=config/dev.json
flutter build linux --dart-define-from-file=config/dev.json
flutter build windows --dart-define-from-file=config/dev.json   # desde Windows
flutter build apk --debug --dart-define-from-file=config/android-emulator.json
```

La primera build de Android descarga Gradle, el NDK y plataformas del SDK
(varios GB, puede tardar más de 30 minutos).

## Drift en web

Drift necesita `web/sqlite3.wasm` y `web/drift_worker.js` de la **misma
release de drift** que aparece en `pubspec.lock` (hoy `drift 2.36.0`). Al
actualizar drift, descárgalos de nuevo:

```bash
V=2.36.0   # versión de drift en pubspec.lock
curl -L -o web/sqlite3.wasm    https://github.com/simolus3/drift/releases/download/drift-$V/sqlite3.wasm
curl -L -o web/drift_worker.js https://github.com/simolus3/drift/releases/download/drift-$V/drift_worker.js
```

En Windows (PowerShell) usa `Invoke-WebRequest -OutFile` con las mismas URLs.
Más detalles: <https://drift.simonbinder.eu/platforms/web/>.

## Pruebas

```bash
flutter test                                  # unitarias y de widgets
flutter test integration_test -d linux --dart-define-from-file=config/dev.json
```

`flutter test` no requiere backend: usa adaptadores HTTP falsos
(`test/helpers/fake_http_client_adapter.dart`, `routing_http_adapter.dart`) y
fakes del repositorio de sesión.

`integration_test/` tiene seis pruebas:

- `app_test.dart`: arranca la app sin backend y espera el login.
- `auth_login_test.dart`: inicia sesión contra la API real, acepta "Cambiar
  PIN" o "Inicio" y cierra sesión. No cambia el PIN, así que se puede repetir.
  Usuario por defecto `qa-admin` (`E2E_USERNAME`); el PIN no tiene valor por
  defecto y se pasa con `--dart-define=E2E_PIN=...` (la prueba falla con un
  mensaje claro si falta).
- `catalog_test.dart`: alta de un producto con precio contra la API real (ver
  "Catálogo").
- `inventory_test.dart`, `pos_test.dart` y `purchases_test.dart`: inventario,
  punto de venta y compras contra la API real (ver sus secciones).

Las que usan la API se corren con los usuarios QA de `demo-b`, nunca con
`admin` de `demo`; los comandos están en "Prueba de integración" de cada
sección.

## Catálogo

Productos con variantes, precio con IVA incluido y su desglose, historial de
precios, códigos de barras, imágenes, categorías, marcas y unidades. Los
importes viajan como texto (`"99.90"`) y en la app son `Decimal`, nunca
`double`. El desglose en vivo usa la misma regla que la API (base redondeada a
centavos, IVA = precio − base); el detalle muestra el que devuelve la API.

### Levantar la API

En `cobros_api` (rama `feature/catalogo`):

```bash
npm run db:up        # PostgreSQL, Redis y MinIO (imágenes)
npm run db:seed      # permisos, roles, unidades y catálogo de ejemplo
npm run db:seed:qa   # organización demo-b y usuarios qa-admin, qa-cajero, qa-almacen
npm run start:dev
```

Los PIN de los usuarios QA salen de `QA_ADMIN_PIN`, `QA_CASHIER_PIN` y
`QA_WAREHOUSE_PIN` del `.env` de la API. `qa-cajero` solo consulta el catálogo
y `qa-almacen` da de alta y edita productos sin precios ni perfil de IVA.

### Validar en Chrome

1. `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json`.
2. En el login, "Cambiar" la organización a `demo-b` y entra con `qa-admin` y
   el PIN de `QA_ADMIN_PIN`.
3. Inicio → Productos → "Nuevo producto": nombre, unidad Pieza y precio
   `99.90`. Debajo del precio aparece "Base $86.12 · IVA 16 % $13.78 · Total
   $99.90"; con el perfil IVA 8 % cambia a $92.50 / $7.40.
4. "Crear producto" lleva al detalle del producto nuevo (el alta no sube
   imágenes: "Podrás agregar imágenes después de guardar").
5. En el detalle, "Subir imagen" y elige un JPEG, PNG o WebP de hasta 5 MB. La
   miniatura se descarga con el token (`GET /products/:id/images/:imageId/content`)
   y se ve en la sección Imágenes; la primera queda como principal. Otros tipos
   responden "Solo se aceptan imágenes JPEG, PNG o WebP" y más de 5 MB "La
   imagen supera el máximo de 5 MB" (la cifra sale de `IMAGE_MAX_BYTES` de la
   API).
6. "Atrás" regresa a la lista, que se recarga; busca el producto por nombre,
   SKU o código de barras.
7. Con `qa-almacen` el formulario no tiene campo de precio y el perfil de IVA
   está deshabilitado; con `qa-cajero` el detalle es de solo lectura.

### Escaneo de códigos

- Web, Android, iOS y macOS: botón de cámara en la lista y en los campos de
  código (`mobile_scanner`; en web descarga su lector ZXing de unpkg, así que
  necesita red). Si la cámara no tiene permiso o no existe, "Escribir el
  código" vuelve al campo de texto.
- Linux y Windows: no hay botón de cámara. Usa un lector USB (escribe el
  código y manda Enter) o el teclado: Enter en la búsqueda busca por código.

### Prueba de integración

Contra la API de `feature/catalogo` levantada en otro puerto (p. ej. 3100,
para no tocar una API en 3000). La prueba comprueba primero que
`GET /api/v1/products` sin token responde 401 y falla si la API no tiene
catálogo. Linux:

```bash
QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
flutter test integration_test/catalog_test.dart -d linux \
  --dart-define-from-file=config/dev.json \
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
  --dart-define=ORGANIZATION_CODE=demo-b \
  --dart-define=E2E_USERNAME=qa-admin --dart-define=E2E_PIN=$QA_ADMIN_PIN
```

Windows (cmd, con `QA_ADMIN_PIN` tomado del `.env` de la API):

```bat
set QA_ADMIN_PIN=<valor de QA_ADMIN_PIN>
flutter test integration_test/catalog_test.dart -d windows ^
  --dart-define-from-file=config/dev.json ^
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 ^
  --dart-define=ORGANIZATION_CODE=demo-b ^
  --dart-define=E2E_USERNAME=qa-admin --dart-define=E2E_PIN=%QA_ADMIN_PIN%
```

El mismo comando con `integration_test/auth_login_test.dart` prueba el login.
Cada corrida de `catalog_test.dart` crea un producto "Prueba integración
<timestamp>" en `demo-b`. Los `--dart-define` sueltos tienen prioridad sobre
`config/dev.json`.

## Inventario

Existencias por almacén, kardex, mínimos, ajustes, transferencias entre
almacenes y almacenes. Cantidades, costos e importes viajan como texto y en la
app son `Decimal`: las cantidades se muestran con la precisión de la unidad
(`1,250.500 kg`, `5 pza`), los costos con 4 decimales (`$10.5714`) y los
valores con 2 (`$63.43`). Aplicar un ajuste, enviar y recibir una transferencia
mandan la cabecera `Idempotency-Key`: "Reintentar" después de un error de red
repite la operación con la misma clave, así que no se aplica dos veces.

### Levantar la API en 3100

En `cobros_api` (rama `feature/inventario`), sin detener una API que ya esté en
3000:

```bash
npm run db:up        # PostgreSQL, Redis y MinIO
npm run db:seed      # permisos, roles, catálogo y existencias de ejemplo de demo
npm run db:seed:qa   # demo-b, usuarios QA y existencias de ejemplo de demo-b
npm run build
PORT=3100 node dist/main.js
```

`db:seed:qa` deja en el almacén `principal` de `demo-b` las existencias de
ejemplo (`DEMOB-SEM-1K` 15 a $72.0000, `DEMOB-CLA-KG` bajo mínimo). En Windows
(cmd) el último paso es `set PORT=3100` y `node dist\main.js`.

### Validar en Chrome

1. `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json --dart-define=ORGANIZATION_CODE=demo-b --dart-define=API_BASE_URL=http://127.0.0.1:3100`.
2. Entra con `qa-admin` y el PIN de `QA_ADMIN_PIN`.
3. Inicio → Existencias: busca `DEMOB` (Enter busca), filtra por almacén,
   "Bajo mínimo" (sale `DEMOB-CLA-KG`) y "Con existencia". Con permiso de
   costos se ven el promedio y el valor.
4. Toca una fila: el kardex muestra el saldo, los movimientos más recientes
   arriba, el filtro de fechas en español ("Selecciona un período") y el botón
   "Mínimo" (vacío quita el mínimo).
5. Inicio → Ajustes → "Nuevo ajuste": almacén `principal`, motivo
   "Corrección", "Agregar partida" → `DEMOB-SEM-1K`, cantidad 1, Entrada.
   "Guardar" abre el borrador; "Aplicar" pide confirmación y la existencia
   sube 1. Con "Conteo físico" la partida muestra "Existencia actual" y pide la
   cantidad contada; el detalle aplicado muestra esperada, contada y diferencia.
6. Inicio → Transferencias → "Nueva transferencia": origen, destino (no lista
   el origen) y partidas con el disponible del origen. "Enviar" y después
   "Recibir": cada partida se precarga con la enviada, el faltante se calcula
   al cambiarla y "Confirmar recepción" se deshabilita si la recibida pasa de la
   enviada.
7. Inicio → Almacenes: alta con sucursal, edición del nombre, "Marcar como
   predeterminado" (no aparece en inactivos ni en el predeterminado),
   desactivar y reactivar.
8. El detalle de un producto muestra sus existencias por variante y almacén
   con el acceso al kardex.

Qué ve cada usuario QA de `demo-b`:

| Usuario | Ve |
| --- | --- |
| `qa-admin` | Todo: existencias con costos, ajustes, transferencias, mínimos y Almacenes |
| `qa-almacen` | Existencias con costos, ajustes, transferencias y mínimos; sin Almacenes |
| `qa-cajero` | Existencias, kardex, ajustes y transferencias de solo lectura: sin costos ni botones de alta, aplicar, enviar, recibir, cancelar o mínimo, y sin Almacenes |

La app solo oculta; la API rechaza con 403 lo que el usuario no puede hacer.

### Escaneo en inventario

Existencias y el buscador de partidas ("Agregar partida") aceptan el código
de barras: cámara en web, Android, iOS y macOS (botón de escanear, la misma
pantalla `/scan` del catálogo) y lector USB en todas las plataformas (escribe
el código y manda Enter). En el buscador de partidas, si el código deja un
solo resultado se elige solo.

### Prueba de integración del inventario

Con la API en 3100 y los dos seeds. La prueba comprueba primero que
`GET /api/v1/inventory/stock` sin token responde 401 (un 404 es una API sin
inventario) y que `DEMOB-SEM-1K` tiene existencia con costo promedio en
`principal`; si no, falla con "Falta la existencia de ejemplo: corre npm run
db:seed:qa en cobros_api". Crea y aplica un ajuste de corrección de entrada de
1, comprueba que la existencia subió 1 y que el folio del ajuste encabeza el
kardex. Cada corrida suma 1 a `DEMOB-SEM-1K`.

```bash
QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
flutter test integration_test/inventory_test.dart -d linux \
  --dart-define-from-file=config/dev.json \
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
  --dart-define=ORGANIZATION_CODE=demo-b \
  --dart-define=E2E_USERNAME=qa-admin --dart-define=E2E_PIN=$QA_ADMIN_PIN
```

En Windows es el mismo comando que el del catálogo con
`integration_test/inventory_test.dart` y `-d windows`.

## Punto de venta y caja

Caja (abrir con fondo inicial, entradas, retiros, cierre con efectivo contado
y corte), punto de venta con carrito, descuentos, pagos combinados (efectivo,
tarjeta y transferencia), venta terminada con el ticket, ventas con
cancelación, transferencias por verificar, cortes, cajas y datos del ticket.
Los precios incluyen IVA; la app calcula una vista previa y el total que vale
es el de la API. El cobro guarda en el equipo (Drift) la clave
`Idempotency-Key` y el cuerpo antes de enviarlo: si la red falla, "Reintentar"
(en el cobro o en el aviso "Hay un cobro sin confirmar" del punto de venta)
repite la misma venta y no se cobra dos veces. El ticket y el corte son PDF de
80 mm generados en la app; no hace falta impresora.

### Levantar la API en 3100

En `cobros_api` (rama `feature/pos-ventas-caja`), sin detener una API que ya
esté en 3000:

```bash
npm run db:up        # PostgreSQL, Redis y MinIO
npm run db:seed      # formas de pago, caja-1 y datos del ticket de demo
npm run db:seed:qa   # demo-b, usuarios QA (con qa-gerente), caja-1 de demo-b
npm run build
PORT=3100 node dist/main.js
```

Los PIN de QA están en `cobros_api/.env` (`QA_ADMIN_PIN`, `QA_GERENTE_PIN`,
`QA_CASHIER_PIN`, `QA_WAREHOUSE_PIN`). `demo` y `demo-b` permiten vender sin
existencia registrada (`allow_negative_stock`).

### Validar en Chrome

1. `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json --dart-define=ORGANIZATION_CODE=demo-b --dart-define=API_BASE_URL=http://127.0.0.1:3100`.
2. Entra con `qa-cajero`. Inicio → Caja: elige `Caja 1`, fondo `500.00`,
   "Abrir caja" y confirma. La caja muestra apertura, ventas y efectivo
   esperado.
3. "Punto de venta": escribe `DEMOB-SEM-1K` y Enter (lo agrega); escribe
   `semilla` sin Enter (busca por texto; `Semilla de pasto 1 kg`). Agrega `DEMOB-CLA-KG` y toca su
   cantidad para poner `0.500`. F2 enfoca la búsqueda y F9 abre el cobro.
4. "Cobrar": agrega Tarjeta con `100.00` y autorización `AUT-123`, toca
   "Exacto" o un monto rápido para el efectivo y "Confirmar cobro". La venta
   terminada muestra folio, total, pagos y cambio.
5. Ticket: "Descargar PDF" descarga `ticket-<FOLIO>.pdf`; "Compartir" en Chrome
   de Linux descarga con el aviso "Tu navegador no permite compartir archivos;
   se descargó el PDF"; "Imprimir" abre el diálogo del navegador; "Enviar por
   WhatsApp" abre `wa.me` en otra pestaña con el texto del ticket (10 dígitos
   se envían con lada 52).
6. Un descuento de 15 % en una partida (el límite es 10 %) pide la autorización
   de un supervisor en el cobro: usa
   `qa-gerente` y su PIN. Sin autorización la venta no se guarda.
7. Caja → "Retiro" mayor que el esperado muestra el mensaje de la API junto al
   importe. "Cerrar caja": captura el contado; antes de confirmar se ve
   "Sobrante $x", "Faltante $x" o "Sin diferencia". Al cerrar se abre el corte
   definitivo con Compartir y Descargar PDF.
8. Con `qa-gerente`: Ventas (filtros, detalle y "Cancelar venta" mientras la
   sesión siga abierta; con tarjeta avisa "Anula el cargo en la terminal"),
   Transferencias por verificar (Verificar y Rechazar con motivo) y Cortes
   (cerrar la caja de otro cajero pide motivo).
9. Con `qa-admin`: Cajas (alta, edición, desactivar y reactivar) y Datos del
   ticket (nombre comercial, pie, dirección y teléfono con vista previa).
10. Existencias: "Existencia negativa" filtra los saldos menores que 0 (salen
    con la etiqueta "Negativa") y el kardex muestra "Venta" y "Cancelación de
    venta" con el folio (enlace a la venta solo con permiso de ver ventas).

| Usuario | Ve |
| --- | --- |
| `qa-admin` | Todo, incluidas Cajas y Datos del ticket |
| `qa-gerente` | Punto de venta, Caja, Ventas de todos, cancelar, autorizar descuentos, Transferencias por verificar y Cortes |
| `qa-cajero` | Punto de venta, Caja (su sesión y su corte) y sus Ventas; descuentos sobre el límite y cancelaciones con el PIN de un supervisor |
| `qa-almacen` | Sin punto de venta ni caja |

### Android (pendiente de prueba manual)

No se compila en la máquina de desarrollo. Con un emulador o un teléfono:

1. `flutter run -d <dispositivo> --dart-define-from-file=config/dev.json --dart-define=ORGANIZATION_CODE=demo-b --dart-define=API_BASE_URL=http://<IP del equipo>:3100`
   (en el emulador la API del equipo es `http://10.0.2.2:3100`).
2. Vende con `qa-cajero` como en Chrome.
3. "Compartir" abre la hoja del sistema; elige WhatsApp: el PDF del ticket
   llega como documento y no aparece ningún aviso.
4. "Descargar PDF" abre la misma hoja con el aviso "Elige Guardar en Archivos
   o en Drive".
5. "Enviar por WhatsApp" abre la app de WhatsApp con el texto del ticket.
6. "Imprimir" aparece si hay un servicio de impresión.

### Windows (pendiente de prueba manual)

1. `flutter build windows --dart-define-from-file=config/dev.json` o
   `flutter run -d windows` con los mismos `--dart-define` que en Chrome.
2. "Compartir" abre la ventana de compartir de Windows 10 1809 o posterior; en
   versiones anteriores guarda el PDF con el aviso "Este equipo no permite
   compartir archivos; se guardó el PDF".
3. "Descargar PDF" abre el diálogo de guardar y muestra la ruta.
4. "Imprimir" abre el diálogo de impresión.
5. "Enviar por WhatsApp" abre `wa.me` en el navegador.

**WhatsApp** (enviar el PDF por Compartir y el texto por enlace) queda como
prueba manual del usuario en Android, Windows y Chrome de Android; en esta
fase no se declara probado.

### Prueba de integración del punto de venta

Con la API en 3100 y los dos seeds. La prueba comprueba que
`GET /api/v1/sales` sin token responde 401 (un 404 es una API sin ventas),
entra con `qa-cajero`, cierra por HTTP con `qa-admin` cualquier sesión abierta
en `caja-1` o de `qa-cajero`, abre `caja-1` con fondo 500.00, vende
`DEMOB-SEM-1K` y 0.500 de `DEMOB-CLA-KG` con tarjeta + efectivo, genera el PDF
del ticket (empieza con `%PDF`) y cierra la caja con el efectivo esperado
("Sin diferencia").

```bash
QA_ADMIN_PIN=$(grep '^QA_ADMIN_PIN=' ../cobros_api/.env | cut -d= -f2)
QA_CASHIER_PIN=$(grep '^QA_CASHIER_PIN=' ../cobros_api/.env | cut -d= -f2)
DISPLAY=:1 flutter test integration_test/pos_test.dart -d linux \
  --dart-define-from-file=config/dev.json \
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
  --dart-define=ORGANIZATION_CODE=demo-b \
  --dart-define=E2E_USERNAME=qa-cajero --dart-define=E2E_PIN=$QA_CASHIER_PIN \
  --dart-define=E2E_ADMIN_PIN=$QA_ADMIN_PIN
```

`E2E_ADMIN_USERNAME` cambia el usuario de la limpieza (por defecto
`qa-admin`). En Windows es el mismo comando con `-d windows` y los PIN puestos a
mano.

## Compras y proveedores

Proveedores con contactos (alta, edición, desactivar y reactivar), órdenes de
compra con borrador → autorizada → parcialmente recibida → recibida (o cerrada
y cancelada con motivo), recepción parcial o completa con factura y contado o
crédito, recepción directa sin orden previa y la orden en PDF tamaño carta con
Compartir, Descargar, Imprimir y WhatsApp. Los costos van **sin IVA**: el IVA
se muestra por tasa y el costo que entra al inventario es el neto de descuento.
Las existencias solo suben al recibir. Recibir y autorizar usan
`Idempotency-Key`: "Reintentar" tras un error de red repite la misma operación.
El PDF y WhatsApp aparecen solo con permiso de ver costos.

### Levantar la API en 3100

En `cobros_api` (rama `feature/compras`), sin detener una API que ya esté en
3000:

```bash
npm run db:up        # PostgreSQL, Redis y MinIO
npm run db:seed      # permisos de compras y el proveedor de ejemplo de demo
npm run db:seed:qa   # demo-b, usuarios QA, "Mayorista del Norte" y la orden OC-MATRIZ-000001
npm run build
PORT=3100 node dist/main.js
```

Los PIN de QA están en `cobros_api/.env` (`QA_ADMIN_PIN`, `QA_GERENTE_PIN`,
`QA_CASHIER_PIN`, `QA_WAREHOUSE_PIN`).

### Validar en Chrome

1. `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json --dart-define=ORGANIZATION_CODE=demo-b --dart-define=API_BASE_URL=http://127.0.0.1:3100`.
2. Entra con `qa-almacen`. Inicio → **Compras** → **Nueva orden**. "Elegir
   proveedor": busca `Mayorista` y elige "Mayorista del Norte"; almacén destino
   `Almacén principal (principal)`. "Agregar partida": `DEMOB-PIN-HU`, cantidad
   `10`, costo sin IVA `100.0000`, descuento 10 %. Los totales muestran
   subtotal, descuento, IVA 16 % y total `$1,044.00`. "Guardar": se abre el
   detalle en **Borrador** con su folio `OC-MATRIZ-…`. "Cerrar sesión".
3. Entra con `qa-gerente`. Compras → la orden → **Autorizar**: el diálogo
   muestra proveedor, partidas, total y la versión revisada; confirma. La
   orden queda **Autorizada** y el historial muestra "Borrador → Autorizada"
   con el usuario. "Cerrar sesión".
4. Entra con `qa-almacen`. Compras → la orden → **Recibir**: la partida trae
   precargado el pendiente (10). Cambia a `4`: aparece el aviso de recepción
   parcial. "Confirmar recepción" y confirma: la orden queda **Parcialmente
   recibida** con la recepción `RC-MATRIZ-…`. Recibe otra vez con los `6`
   restantes: **Recibida**.
5. Inicio → Existencias: busca `DEMOB-PIN-HU`; la existencia subió 10. Toca la
   fila: el kardex muestra arriba dos "Recepción de compra" a `$90.0000` (sin
   IVA) con `RC-… (OC-…)`; el enlace lleva a la orden.
6. Recepción directa: Compras → **Recepción directa**. Proveedor, almacén,
   partida `DEMOB-MAN-01` con cantidad y costo, folio de la factura y
   Contado o Crédito (con crédito se ve el vencimiento). "Registrar recepción"
   y confirma: se abre la orden **Recibida** con la etiqueta "Recepción
   directa", sin autorizador. El filtro "Recepciones directas" de la lista la
   muestra.
7. PDF de la orden (en el detalle): "Descargar PDF" descarga
   `orden-compra-<FOLIO>.pdf`; "Compartir" en Chrome de Linux descarga con el
   aviso "Tu navegador no permite compartir archivos; se descargó el PDF";
   "Imprimir" abre el diálogo del navegador. Un borrador sale con la marca
   "BORRADOR" y una cancelada con "CANCELADA".
8. "Enviar por WhatsApp" abre el diálogo con sugerencias: "Proveedor" (el
   teléfono del proveedor) y cada contacto (para "Mayorista del Norte", "Laura
   Méndez"); elige una o escribe otro número y abre `wa.me` en otra pestaña con
   el folio, las partidas y el total.
9. Con `qa-gerente`: Proveedores → "Nuevo proveedor" (RFC en minúsculas se
   guarda en mayúsculas; uno repetido muestra el error de la API), contactos,
   desactivar y reactivar. En Compras: "Cerrar" una orden parcialmente recibida
   y "Cancelar" un borrador o una autorizada, los dos con motivo; filtros por
   estado, proveedor, almacén, fechas, "Por vencer" y "Vencidas".

| Usuario | Ve |
| --- | --- |
| `qa-admin` | Todo: Proveedores (con alta y edición) y Compras con todas las acciones |
| `qa-gerente` | Proveedores (alta, edición, desactivar y reactivar) y Compras: crear, editar, autorizar, recibir, recepción directa, cerrar, cancelar, PDF y WhatsApp |
| `qa-almacen` | Proveedores (solo consulta) y Compras: crear y editar borradores, recibir, recepción directa, PDF y WhatsApp; sin Autorizar, Cerrar ni Cancelar |
| `qa-cajero` | Sin Proveedores ni Compras |

### Prueba de integración de compras

Con la API de `feature/compras` en 3100 y los dos seeds. La prueba comprueba
que `GET /api/v1/purchase-orders` sin token responde 401 (un 404 es una API
sin compras); `qa-almacen` crea una orden de 1 `DEMOB-PIN-BL` a 310.0000 con
"Mayorista del Norte" en `principal` (total `$359.60`), `qa-gerente` la
autoriza y `qa-almacen` la recibe completa; la existencia sube 1 y el kardex
muestra arriba "Recepción de compra" con `RC-… (OC-…)`. Cada corrida sube 1 la
existencia de `DEMOB-PIN-BL` sin cambiar su promedio.

```bash
QA_WAREHOUSE_PIN=$(grep '^QA_WAREHOUSE_PIN=' ../cobros_api/.env | cut -d= -f2)
QA_GERENTE_PIN=$(grep '^QA_GERENTE_PIN=' ../cobros_api/.env | cut -d= -f2)
DISPLAY=:1 flutter test integration_test/purchases_test.dart -d linux \
  --dart-define-from-file=config/dev.json \
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 \
  --dart-define=ORGANIZATION_CODE=demo-b \
  --dart-define=E2E_WAREHOUSE_PIN=$QA_WAREHOUSE_PIN \
  --dart-define=E2E_MANAGER_PIN=$QA_GERENTE_PIN
```

`E2E_WAREHOUSE_USERNAME` y `E2E_MANAGER_USERNAME` cambian los usuarios (por
defecto `qa-almacen` y `qa-gerente`). Para no dejar los PIN en la línea de
comandos, ponlos en un JSON temporal
(`{"E2E_WAREHOUSE_PIN": "…", "E2E_MANAGER_PIN": "…"}`) y pásalo con un segundo
`--dart-define-from-file`; bórralo al terminar.

En Windows (PowerShell, desde `cobros_front`):

```powershell
$env:QA_WAREHOUSE_PIN = (Select-String '^QA_WAREHOUSE_PIN=' ..\cobros_api\.env).Line.Split('=')[1]
$env:QA_GERENTE_PIN = (Select-String '^QA_GERENTE_PIN=' ..\cobros_api\.env).Line.Split('=')[1]
flutter test integration_test/purchases_test.dart -d windows `
  --dart-define-from-file=config/dev.json `
  --dart-define=API_BASE_URL=http://127.0.0.1:3100 `
  --dart-define=ORGANIZATION_CODE=demo-b `
  "--dart-define=E2E_WAREHOUSE_PIN=$env:QA_WAREHOUSE_PIN" `
  "--dart-define=E2E_MANAGER_PIN=$env:QA_GERENTE_PIN"
```

## Trabajar en Windows

1. Instala Git for Windows reciente (2.42 o superior; el repositorio usa
   objetos SHA-256) y desactiva la conversión de finales de línea en este
   repositorio: `git config core.autocrlf false`. `.gitattributes` ya fuerza LF.
2. Instala Flutter 3.50.3 y agrega `flutter\bin` al `PATH`.
3. Instala Visual Studio 2022 con "Desarrollo para el escritorio con C++".
4. Instala Android Studio, desde *SDK Manager* agrega *Android SDK
   Command-line Tools* y ejecuta `flutter doctor --android-licenses`.
5. Instala Chrome.
6. Clona y ejecuta:

   ```powershell
   git clone https://github.com/juarezriveradiego23/cobros_front.git
   cd cobros_front
   flutter pub get
   flutter test
   flutter run -d windows --dart-define-from-file=config/dev.json
   ```

## Ramas

- `main`: estable.
- `develop`: integración.
- `feature/*`: trabajo en curso, se integra a `develop`.
