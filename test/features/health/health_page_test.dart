import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/core/database/app_database.dart';
import 'package:cobros_front/core/database/database_provider.dart';
import 'package:cobros_front/features/health/data/health_api.dart';
import 'package:cobros_front/features/health/domain/health_status.dart';
import 'package:cobros_front/features/health/presentation/health_page.dart';
import 'package:cobros_front/features/health/presentation/health_providers.dart';

class _FakeHealthApi implements HealthApi {
  _FakeHealthApi(this.result);

  final HealthStatus result;

  @override
  Future<HealthStatus> fetch() async => result;
}

Future<void> _pumpApp(WidgetTester tester, HealthStatus status) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  // HealthPage en /status, sin la app completa (que pide sesión).
  final router = GoRouter(
    initialLocation: '/status',
    routes: [
      GoRoute(path: '/status', builder: (context, state) => const HealthPage()),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      // Riverpod 3 reintenta providers fallidos; en tests no queremos timers.
      retry: (_, _) => null,
      overrides: [
        healthApiProvider.overrideWithValue(_FakeHealthApi(status)),
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  // La consulta a la base en memoria se resuelve fuera del reloj falso.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('muestra backend ok y base local', (tester) async {
    await _pumpApp(
      tester,
      const HealthStatus(
        overall: ApiOverall.ok,
        database: ComponentStatus.up,
        redis: ComponentStatus.up,
      ),
    );

    expect(find.text('Estado del sistema'), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);
    expect(find.text('up'), findsNWidgets(2));
    expect(find.text('ok (0 registros)'), findsOneWidget);
  });

  testWidgets('muestra backend sin conexión', (tester) async {
    await _pumpApp(tester, HealthStatus.unreachable('sin conexión'));

    expect(find.text('sin conexión'), findsNWidgets(2));
    expect(find.text('unknown'), findsNWidgets(2));
  });
}
