/// Configuración de compilación.
///
/// Los valores se inyectan con `--dart-define-from-file=config/dev.json`
/// (o `--dart-define=CLAVE=valor`). Si no se pasan, se usan los valores por
/// defecto pensados para desarrollo local.
abstract final class AppConfig {
  /// URL base del backend (cobros_api). En el emulador de Android usar
  /// `http://10.0.2.2:3000` (ver `config/android-emulator.json`).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );

  /// Entorno lógico de la app: `dev`, `staging`, `prod`.
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  /// Código de organización por defecto en el login. El último código usado
  /// con éxito (guardado en el dispositivo) tiene prioridad sobre este.
  static const String organizationCode = String.fromEnvironment(
    'ORGANIZATION_CODE',
    defaultValue: 'demo',
  );
}
