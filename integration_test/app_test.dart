// Prueba de humo en dispositivo/emulador:
//   flutter test integration_test -d <dispositivo>
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:cobros_front/app/app.dart';
import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';
import 'package:cobros_front/features/health/presentation/health_providers.dart';

class _FakeHealthApi implements HealthApi {
  @override
  Future<HealthStatus> fetch() async => const HealthStatus(
    overall: ApiOverall.ok,
    database: ComponentStatus.up,
    redis: ComponentStatus.up,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('la app arranca y muestra el estado', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          healthApiProvider.overrideWithValue(_FakeHealthApi()),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const CobrosApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Estado del sistema'), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);
  });
}
