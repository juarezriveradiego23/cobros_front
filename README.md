# cobros_front

Cliente Flutter de la plataforma integral comercial (cobros). Corre en web,
Android, Linux y Windows (iOS/macOS se compilan solo desde macOS). El backend
vive en el repositorio hermano `cobros_api` (NestJS).

Por ahora solo está la ambientación: estructura de carpetas, configuración,
base de datos local (Drift) y una pantalla de diagnóstico que consulta
`GET /api/v1/health` del backend.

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
    network/      # Dio
    security/     # flutter_secure_storage
    sync/         # cola de sincronización offline (pendiente)
  features/
    health/       # data / domain / presentation
  shared/         # widgets, models, extensions comunes
assets/images/    # recursos (declararlos en pubspec.yaml cuando existan)
config/           # archivos para --dart-define-from-file
integration_test/ # pruebas en dispositivo
test/             # pruebas unitarias y de widgets
tool/             # utilidades de línea de comandos
web/              # incluye sqlite3.wasm y drift_worker.js para Drift en web
```

Estado: Riverpod 3 (sin generación de código). Navegación: go_router.
UI: `package:flutter/material.dart` (Material 3).

> Flutter 3.47+ marca `package:flutter/material.dart` como obsoleto en favor
> de `package:material_ui`. El proyecto usa `flutter/material.dart` por
> decisión explícita; cada import lleva `// ignore: deprecated_member_use`
> para que `flutter analyze` quede limpio.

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

La URL del backend se inyecta en compilación:

| Archivo | `API_BASE_URL` | Uso |
| --- | --- | --- |
| `config/dev.json` | `http://localhost:3000` | web, Linux, Windows |
| `config/android-emulator.json` | `http://10.0.2.2:3000` | emulador de Android (10.0.2.2 es el `localhost` de la PC) |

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

Comprobar el backend desde la terminal (sin abrir la app):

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
flutter test integration_test -d linux        # en un dispositivo/escritorio
```

Las pruebas de `HealthApi` usan un `HttpClientAdapter` falso
(`test/helpers/fake_http_client_adapter.dart`), no requieren backend.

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
