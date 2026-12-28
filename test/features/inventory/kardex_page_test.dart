import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/routing_http_adapter.dart';

final String _kardex = kardexPath('v-1', 'w-1');

Future<(ProviderContainer, FakeInventoryBackend)> _open(
  WidgetTester tester, {
  Set<String> permissions = const {'inventory.read'},
}) async {
  final backend = FakeInventoryBackend();
  backend.adapter
    ..on(
      'GET',
      _kardex,
      (_) => FakeResponse(
        200,
        kardexPageJson(
          items: [
            kardexEntryJson(
              id: 'm-2',
              sequence: 2,
              type: 'adjustment_out',
              direction: 'outbound',
              quantity: '-2',
              onHandAfter: '24',
              document: {
                'type': 'adjustment',
                'id': 'adj-2',
                'folio': 'AJ-000002',
              },
            ),
            kardexEntryJson(onHandAfter: '26', document: null),
          ],
        ),
      ),
    )
    ..on(
      'PUT',
      minimumPath('v-1', 'w-1'),
      (_) => FakeResponse(200, stockEntryJson(minimum: '10')),
    );
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...backend.overrides,
  ]);
  container.read(appRouterProvider).go('/inventory/kardex/v-1/w-1');
  await tester.pumpAndSettle();
  return (container, backend);
}

void main() {
  testWidgets('pide order=desc y muestra saldo, tipos, folio y usuario', (
    tester,
  ) async {
    final (_, backend) = await _open(tester);
    expect(backend.adapter.last('GET', _kardex).uri.queryParameters, {
      'order': 'desc',
      'page': '1',
      'pageSize': '20',
    });
    expect(find.text('Existencia 24 pza · Disponible 24 pza'), findsOneWidget);
    expect(find.text('Mínimo 30 pza'), findsOneWidget);
    expect(find.text('Ajuste de salida'), findsOneWidget);
    expect(find.text('AJ-000002'), findsOneWidget);
    expect(find.text('-2 pza'), findsOneWidget);
    expect(find.text('+5 pza'), findsOneWidget);
    expect(find.text('Saldo 26 pza'), findsOneWidget);
    expect(find.textContaining('admin'), findsNWidgets(2));
    // Sin inventory.adjust no hay botón de mínimo.
    expect(find.byKey(const Key('kardex-minimum')), findsNothing);
  });

  testWidgets('el selector de fechas sale en español y el rango elegido va en '
      'from/to con dayRangeToQuery', (tester) async {
    final (_, backend) = await _open(tester);
    await tester.tap(find.byKey(const Key('kardex-dates')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona un período'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
    expect(find.text('Select range'), findsNothing);
    expect(find.text('Save'), findsNothing);

    // Captura del rango por texto (modo de entrada del selector).
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(TextField).first),
    );
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month, now.day);
    await tester.enterText(
      find.byType(TextField).at(0),
      localizations.formatCompactDate(start),
    );
    await tester.enterText(
      find.byType(TextField).at(1),
      localizations.formatCompactDate(end),
    );
    await tester.tap(find.text(localizations.okButtonLabel));
    await tester.pumpAndSettle();

    final expected = dayRangeToQuery(start, end);
    final query = backend.adapter.last('GET', _kardex).uri.queryParameters;
    expect(query['from'], expected.from);
    expect(query['to'], expected.to);
    expect(query['order'], 'desc');
    expect(backend.adapter.count('GET', _kardex), 2);
  });

  testWidgets('con inventory.adjust el mínimo se guarda y vacío lo quita', (
    tester,
  ) async {
    final (_, backend) = await _open(
      tester,
      permissions: {'inventory.read', 'inventory.adjust'},
    );
    final path = minimumPath('v-1', 'w-1');
    await tester.tap(find.byKey(const Key('kardex-minimum')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('minimum-quantity'));
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      '30',
    );
    await tester.enterText(field, '1.5');
    await tester.pumpAndSettle();
    expect(find.text('Esta unidad no admite decimales'), findsOneWidget);
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.count('PUT', path), 0);

    await tester.enterText(field, '10');
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.last('PUT', path).data, {'minimumQuantity': '10'});
    expect(find.byKey(const Key('minimum-quantity')), findsNothing);

    await tester.tap(find.byKey(const Key('kardex-minimum')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('minimum-quantity')), '');
    await tester.tap(find.byKey(const Key('minimum-save')));
    await tester.pumpAndSettle();
    expect(backend.adapter.last('PUT', path).data, {'minimumQuantity': null});
  });

  testWidgets('sin inventory.read la ruta lleva al inicio', (tester) async {
    final (container, backend) = await _open(tester, permissions: {});
    expect(container.read(appRouterProvider).state.uri.path, '/');
    expect(backend.adapter.count('GET', _kardex), 0);
  });
}
