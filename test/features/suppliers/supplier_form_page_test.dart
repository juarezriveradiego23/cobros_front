import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/app/router/app_router.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_inventory_api.dart';
import '../../helpers/fake_suppliers_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _manage = {'suppliers.read', 'suppliers.manage'};

Future<(ProviderContainer, FakeSuppliersBackend)> _open(
  WidgetTester tester,
  String location, {
  Set<String> permissions = _manage,
  FakeSuppliersBackend? backend,
}) async {
  final b = backend ?? FakeSuppliersBackend();
  final container = await pumpCobrosApp(tester, [
    ...authOverrides(
      FakeAuthRepository(restoreUser: testUser(permissions: permissions)),
    ),
    ...b.overrides,
  ]);
  container.read(appRouterProvider).go(location);
  await tester.pumpAndSettle();
  // La lista de abajo carga en el último cuadro.
  await tester.pumpAndSettle();
  return (container, b);
}

String _text(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('supplier-save')));
  await tester.tap(find.byKey(const Key('supplier-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('alta: valida el RFC y manda los datos normalizados con los '
      'contactos', (tester) async {
    final (container, backend) = await _open(tester, '/suppliers/new');
    backend.adapter.on(
      'POST',
      SuppliersApi.path,
      (_) => FakeResponse(201, supplierDetailJson(id: 'sup-9')),
    );
    expect(find.text('Nuevo proveedor'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('supplier-legal-name')),
      ' Herrajes del Bajío ',
    );
    await tester.enterText(
      find.byKey(const Key('supplier-rfc')),
      'abc991332xx1',
    );
    await tester.enterText(find.byKey(const Key('supplier-credit-days')), '15');
    await _save(tester);
    expect(find.text(rfcDateMessage), findsOneWidget);
    expect(backend.adapter.count('POST', SuppliersApi.path), 0);

    await tester.enterText(
      find.byKey(const Key('supplier-rfc')),
      'hba0101016a1',
    );
    await tester.ensureVisible(find.byKey(const Key('contacts-add')));
    await tester.tap(find.byKey(const Key('contacts-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('contact-0-name')), 'Pedro');
    await tester.enterText(
      find.byKey(const Key('contact-0-phone')),
      '442 123 4567',
    );
    await _save(tester);

    final body = backend.adapter.last('POST', SuppliersApi.path).data as Map;
    expect(body['legalName'], 'Herrajes del Bajío');
    expect(body['rfc'], 'HBA0101016A1');
    expect(body['tradeName'], isNull);
    expect(body['creditDays'], 15);
    expect(body['contacts'], [
      {
        'name': 'Pedro',
        'jobTitle': null,
        'phone': '442 123 4567',
        'email': null,
      },
    ]);
    // El alta vuelve a la lista.
    expect(container.read(appRouterProvider).state.uri.path, '/suppliers');
  });

  testWidgets('edición: precarga, guarda con PUT y muestra '
      'supplier_rfc_taken junto al RFC', (tester) async {
    final (_, backend) = await _open(tester, '/suppliers/sup-1');
    expect(find.text('Editar proveedor'), findsOneWidget);
    expect(
      _text(tester, const Key('supplier-legal-name')),
      'Ferretería Mayorista del Norte, S.A. de C.V.',
    );
    expect(_text(tester, const Key('supplier-credit-days')), '30');
    expect(_text(tester, const Key('contact-0-name')), 'Laura Méndez');

    var calls = 0;
    backend.adapter.on(
      'PUT',
      supplierPath('sup-1'),
      (_) => ++calls == 1
          ? FakeResponse(
              409,
              errorJson(409, 'supplier_rfc_taken', 'Ya existe un proveedor'),
            )
          : FakeResponse(200, supplierDetailJson(tradeName: 'Norte')),
    );
    await _save(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('supplier-rfc')),
        matching: find.text('Ya existe un proveedor con ese RFC.'),
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('supplier-trade-name')),
      'Norte',
    );
    await _save(tester);
    final body = backend.adapter.last('PUT', supplierPath('sup-1')).data as Map;
    expect(body['tradeName'], 'Norte');
    expect((body['contacts'] as List).single['name'], 'Laura Méndez');
    expect(
      find.descendant(
        of: find.byKey(const Key('supplier-rfc')),
        matching: find.text('Ya existe un proveedor con ese RFC.'),
      ),
      findsNothing,
    );
  });

  testWidgets('quitar un contacto y el máximo de $maxSupplierContacts', (
    tester,
  ) async {
    await _open(tester, '/suppliers/sup-1');
    final add = find.byKey(const Key('contacts-add'));
    for (var i = 1; i < maxSupplierContacts; i++) {
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextButton>(add).onPressed, isNull);
    expect(find.text('Máximo $maxSupplierContacts contactos'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('contact-0-remove')));
    await tester.tap(find.byKey(const Key('contact-0-remove')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(add).onPressed, isNotNull);
    expect(find.text('Laura Méndez'), findsNothing);
  });

  testWidgets('desactivar pide confirmación y deja el chip "Inactivo"', (
    tester,
  ) async {
    final (_, backend) = await _open(tester, '/suppliers/sup-1');
    backend.adapter.on(
      'POST',
      supplierDeactivatePath('sup-1'),
      (_) => FakeResponse(200, supplierDetailJson(isActive: false)),
    );
    await tester.ensureVisible(find.byKey(const Key('supplier-deactivate')));
    await tester.tap(find.byKey(const Key('supplier-deactivate')));
    await tester.pumpAndSettle();
    expect(find.text('Desactivar proveedor'), findsOneWidget);
    await tester.tap(find.byKey(const Key('supplier-status-confirm')));
    await tester.pumpAndSettle();

    expect(backend.adapter.count('POST', supplierDeactivatePath('sup-1')), 1);
    expect(find.byKey(const Key('supplier-inactive')), findsOneWidget);
    expect(find.byKey(const Key('supplier-reactivate')), findsOneWidget);
  });

  testWidgets('sin suppliers.manage se ve de solo lectura', (tester) async {
    await _open(tester, '/suppliers/sup-1', permissions: {'suppliers.read'});
    expect(find.text('Proveedor'), findsOneWidget);
    expect(find.byKey(const Key('supplier-save')), findsNothing);
    expect(find.byKey(const Key('supplier-deactivate')), findsNothing);
    expect(find.byKey(const Key('contacts-add')), findsNothing);
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('supplier-legal-name')),
        matching: find.byType(TextField),
      ),
    );
    expect(field.enabled, isFalse);
  });
}
