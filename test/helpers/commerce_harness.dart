import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/core/device/device_id.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/pos/data/pos_cart_store.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

import 'auth_fakes.dart';
import 'auth_fixtures.dart';
import 'fake_document_exporter.dart';
import 'fake_sales_api.dart';
import 'memory_pos_cart_store.dart';

/// Carga las fuentes del PDF fuera del reloj falso de `testWidgets` (en
/// `setUpAll`); así la generación del PDF termina dentro de `pump`.
Future<void> preloadTicketFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await TicketFonts.load();
}

/// Monta [home] con las APIs de [backend], el usuario con [permissions], un
/// [FakeDocumentExporter] y los PDF sin comprimir. Sin router: para
/// diálogos y páginas que no navegan.
Future<void> pumpCommerce(
  WidgetTester tester, {
  required FakeSalesBackend backend,
  required Widget home,
  Set<String> permissions = const {},
  FakeDocumentExporter? exporter,
  List<Override> overrides = const [],
}) async {
  useTallSurface(tester);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(
          testUser(permissions: permissions),
        ),
        ...backend.overrides,
        documentExporterProvider.overrideWithValue(
          exporter ?? FakeDocumentExporter(),
        ),
        pdfCompressionProvider.overrideWithValue(false),
        ...overrides,
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

/// Permisos del Cajero (design §5.3).
const Set<String> cashierPermissions = {
  'products.read',
  'inventory.read',
  'sales.create',
  'sales.read',
  'cash.open',
  'cash.close',
  'cash.movements',
};

/// Monta la app completa (router incluido) con las APIs de [backend], el
/// carrito en [store] y el usuario con [permissions], y abre [location].
Future<ProviderContainer> pumpCommerceApp(
  WidgetTester tester, {
  required FakeSalesBackend backend,
  required String location,
  MemoryPosCartStore? store,
  Set<String> permissions = cashierPermissions,
  FakeDocumentExporter? exporter,
  List<Override> overrides = const [],
}) async {
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
    posCartStoreProvider.overrideWithValue(store ?? MemoryPosCartStore()),
    deviceIdProvider.overrideWith(
      (ref) async => '6f1c2a5e-6a7b-4c1d-9e2f-0a1b2c3d4e5f',
    ),
    documentExporterProvider.overrideWithValue(
      exporter ?? FakeDocumentExporter(),
    ),
    pdfCompressionProvider.overrideWithValue(false),
    ...overrides,
  ]);
  container.read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
  return container;
}

/// Ruta actual del router.
String currentLocation(ProviderContainer container) =>
    container.read(appRouterProvider).state.uri.path;

/// Botón "Abrir" que abre un diálogo con [open] y guarda su resultado.
class DialogLauncher<T> extends StatefulWidget {
  const DialogLauncher({super.key, required this.open, required this.onResult});

  final Future<T> Function(BuildContext context) open;
  final void Function(T result) onResult;

  @override
  State<DialogLauncher<T>> createState() => _DialogLauncherState<T>();
}

class _DialogLauncherState<T> extends State<DialogLauncher<T>> {
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        key: const Key('launch'),
        onPressed: () async => widget.onResult(await widget.open(context)),
        child: const Text('Abrir'),
      ),
    ),
  );
}

/// Texto de un `TextField` por su clave.
String fieldText(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

/// `onPressed` no nulo del botón con [key].
bool buttonEnabled(WidgetTester tester, Key key) {
  final widget = tester.widget(find.byKey(key));
  return switch (widget) {
    ButtonStyleButton(:final onPressed) => onPressed != null,
    IconButton(:final onPressed) => onPressed != null,
    _ => throw StateError('No es un botón: $widget'),
  };
}
