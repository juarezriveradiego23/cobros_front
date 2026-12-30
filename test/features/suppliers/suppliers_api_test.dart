import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_failure.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';

import '../../helpers/fake_inventory_api.dart' show errorJson;
import '../../helpers/fake_suppliers_api.dart';
import '../../helpers/routing_http_adapter.dart';

void main() {
  late FakeSuppliersBackend backend;
  setUp(() => backend = FakeSuppliersBackend());

  test('list manda search, status y página; lee la página', () async {
    final page = await backend.api.list(
      search: '  norte ',
      status: CatalogStatus.all,
      page: 2,
      pageSize: 10,
    );
    expect(backend.adapter.last('GET', SuppliersApi.path).uri.queryParameters, {
      'search': 'norte',
      'status': 'all',
      'page': '2',
      'pageSize': '10',
    });
    final s = page.items.single;
    expect(s.legalName, 'Ferretería Mayorista del Norte, S.A. de C.V.');
    expect(s.displayName, 'Mayorista del Norte');
    expect(s.rfc, 'FMN020202CD2');
    expect(s.creditDays, 30);
    expect(s.contactCount, 1);
    expect(s.isActive, isTrue);
  });

  test('list por defecto pide status=active y no manda search vacío', () async {
    await backend.api.list(search: '   ');
    expect(backend.adapter.last('GET', SuppliersApi.path).uri.queryParameters, {
      'status': 'active',
      'page': '1',
      'pageSize': '20',
    });
  });

  test('get lee el detalle con los contactos en orden', () async {
    backend.adapter.on(
      'GET',
      supplierPath('sup-1'),
      (_) => FakeResponse(
        200,
        supplierDetailJson(
          address: 'Av. Industrial 100, Monterrey',
          contacts: [
            supplierContactJson(),
            supplierContactJson(
              id: 'sc-2',
              name: 'Pedro Ruiz',
              jobTitle: null,
              phone: null,
              email: null,
            ),
          ],
        ),
      ),
    );
    final d = await backend.api.get('sup-1');
    expect(d.address, 'Av. Industrial 100, Monterrey');
    expect(d.contacts.map((c) => c.name), ['Laura Méndez', 'Pedro Ruiz']);
    expect(d.contacts.first.phone, '8187654321');
    expect(d.contacts.last.jobTitle, isNull);
    expect(d.contactCount, 2);
    expect(d.deactivatedAt, isNull);
  });

  test('create y update mandan todas las claves (vacío → null), el RFC '
      'normalizado y los contactos sin id', () async {
    backend.adapter
      ..on(
        'POST',
        SuppliersApi.path,
        (_) => FakeResponse(201, supplierDetailJson()),
      )
      ..on(
        'PUT',
        supplierPath('sup-1'),
        (_) => FakeResponse(200, supplierDetailJson()),
      );
    const draft = SupplierDraft(
      legalName: '  Ferretería Mayorista del Norte, S.A. de C.V. ',
      tradeName: ' ',
      rfc: ' fmn020202cd2 ',
      phone: '81 1234 5678',
      creditDays: 30,
      contacts: [
        SupplierContactDraft(name: ' Laura Méndez ', jobTitle: 'Ventas'),
      ],
    );
    await backend.api.create(draft);
    final expected = {
      'legalName': 'Ferretería Mayorista del Norte, S.A. de C.V.',
      'tradeName': null,
      'rfc': 'FMN020202CD2',
      'phone': '81 1234 5678',
      'email': null,
      'address': null,
      'creditDays': 30,
      'notes': null,
      'contacts': [
        {
          'name': 'Laura Méndez',
          'jobTitle': 'Ventas',
          'phone': null,
          'email': null,
        },
      ],
    };
    expect(backend.adapter.last('POST', SuppliersApi.path).data, expected);

    final detail = await backend.api.get('sup-1');
    await backend.api.update('sup-1', detail.toDraft());
    final body =
        backend.adapter.last('PUT', supplierPath('sup-1')).data
            as Map<String, dynamic>;
    expect(body['tradeName'], 'Mayorista del Norte');
    expect(body['contacts'], [
      {
        'name': 'Laura Méndez',
        'jobTitle': 'Ventas',
        'phone': '8187654321',
        'email': 'ventas@mayoristanorte.example',
      },
    ]);
  });

  test('deactivate y reactivate sin Idempotency-Key', () async {
    backend.adapter
      ..on(
        'POST',
        supplierDeactivatePath('sup-1'),
        (_) => FakeResponse(200, supplierDetailJson(isActive: false)),
      )
      ..on(
        'POST',
        supplierReactivatePath('sup-1'),
        (_) => FakeResponse(200, supplierDetailJson()),
      );
    final off = await backend.api.deactivate('sup-1');
    expect(off.isActive, isFalse);
    expect(off.deactivatedAt, isNotNull);
    final on = await backend.api.reactivate('sup-1');
    expect(on.isActive, isTrue);
    for (final path in [
      supplierDeactivatePath('sup-1'),
      supplierReactivatePath('sup-1'),
    ]) {
      expect(
        backend.adapter.last('POST', path).headers['Idempotency-Key'],
        isNull,
      );
    }
  });

  test('errores: invalid_rfc con el mensaje de la API, RFC tomado, no '
      'existe', () async {
    backend.adapter.on(
      'POST',
      SuppliersApi.path,
      (_) => FakeResponse(
        400,
        errorJson(
          400,
          'invalid_rfc',
          'La fecha del RFC (AAMMDD) no es una '
              'fecha válida',
        ),
      ),
    );
    Future<SupplierFailure> failure(Future<Object?> call) async {
      try {
        await call;
      } on ApiError catch (e) {
        return SupplierFailure.from(e);
      }
      fail('Se esperaba un error');
    }

    final rfc = await failure(
      backend.api.create(
        const SupplierDraft(legalName: 'X', rfc: 'ABC991332XX1'),
      ),
    );
    expect(rfc.code, 'invalid_rfc');
    expect(rfc.message, 'La fecha del RFC (AAMMDD) no es una fecha válida');

    backend.adapter.on(
      'POST',
      SuppliersApi.path,
      (_) => FakeResponse(
        409,
        errorJson(
          409,
          'supplier_rfc_taken',
          'Ya existe un proveedor con ese RFC',
        ),
      ),
    );
    final taken = await failure(
      backend.api.create(
        const SupplierDraft(legalName: 'X', rfc: 'FMN020202CD2'),
      ),
    );
    expect(taken.message, SupplierFailure.messages['supplier_rfc_taken']);
    expect(taken.statusCode, 409);

    backend.adapter.on(
      'GET',
      supplierPath('nope'),
      (_) => FakeResponse(
        404,
        errorJson(404, 'supplier_not_found', 'El proveedor no existe'),
      ),
    );
    final missing = await failure(backend.api.get('nope'));
    expect(missing.message, 'El proveedor no existe.');

    backend.adapter.on(
      'POST',
      SuppliersApi.path,
      (_) => FakeResponse(400, {
        'statusCode': 400,
        'message': ['legalName debe tener de 1 a 150 caracteres'],
        'errorCode': 'validation_failed',
      }),
    );
    final invalid = await failure(
      backend.api.create(const SupplierDraft(legalName: '')),
    );
    expect(
      invalid.message,
      'Revisa los datos: legalName debe tener de 1 a 150 caracteres',
    );
  });
}
