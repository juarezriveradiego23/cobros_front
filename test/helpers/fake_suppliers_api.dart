import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/presentation/suppliers_providers.dart';

import 'routing_http_adapter.dart';

/// Respuestas de ejemplo de proveedores: el de `demo-b` del seed
/// ("Ferretería Mayorista del Norte", 30 días, contacto Laura Méndez).
const String supplierDate = '2026-12-29T18:00:00.000Z';

String supplierPath(String id) => '${SuppliersApi.path}/$id';
String supplierDeactivatePath(String id) =>
    '${SuppliersApi.path}/$id/deactivate';
String supplierReactivatePath(String id) =>
    '${SuppliersApi.path}/$id/reactivate';

Map<String, dynamic> supplierContactJson({
  String id = 'sc-1',
  String name = 'Laura Méndez',
  String? jobTitle = 'Ventas',
  String? phone = '8187654321',
  String? email = 'ventas@mayoristanorte.example',
}) => {
  'id': id,
  'name': name,
  'jobTitle': jobTitle,
  'phone': phone,
  'email': email,
};

Map<String, dynamic> supplierSummaryJson({
  String id = 'sup-1',
  String legalName = 'Ferretería Mayorista del Norte, S.A. de C.V.',
  String? tradeName = 'Mayorista del Norte',
  String? rfc = 'FMN020202CD2',
  String? phone = '8112345678',
  String? email,
  int creditDays = 30,
  bool isActive = true,
  int contactCount = 1,
}) => {
  'id': id,
  'legalName': legalName,
  'tradeName': tradeName,
  'rfc': rfc,
  'phone': phone,
  'email': email,
  'creditDays': creditDays,
  'isActive': isActive,
  'contactCount': contactCount,
  'updatedAt': supplierDate,
};

Map<String, dynamic> supplierDetailJson({
  String id = 'sup-1',
  String legalName = 'Ferretería Mayorista del Norte, S.A. de C.V.',
  String? tradeName = 'Mayorista del Norte',
  String? rfc = 'FMN020202CD2',
  String? phone = '8112345678',
  int creditDays = 30,
  bool isActive = true,
  String? address,
  String? notes,
  List<Map<String, dynamic>>? contacts,
}) {
  final list = contacts ?? [supplierContactJson()];
  return {
    ...supplierSummaryJson(
      id: id,
      legalName: legalName,
      tradeName: tradeName,
      rfc: rfc,
      phone: phone,
      creditDays: creditDays,
      isActive: isActive,
      contactCount: list.length,
    ),
    'address': address,
    'notes': notes,
    'contacts': list,
    'createdAt': supplierDate,
    'deactivatedAt': isActive ? null : supplierDate,
  };
}

/// [SuppliersApi] real sobre un [RoutingHttpAdapter]. `GET /suppliers`
/// responde el proveedor de ejemplo y `GET /suppliers/sup-1` su detalle.
class FakeSuppliersBackend {
  FakeSuppliersBackend() {
    dio.httpClientAdapter = adapter;
    adapter
      ..on(
        'GET',
        SuppliersApi.path,
        (_) => FakeResponse(200, {
          'items': [supplierSummaryJson()],
          'total': 1,
          'page': 1,
          'pageSize': 20,
        }),
      )
      ..on(
        'GET',
        supplierPath('sup-1'),
        (_) => FakeResponse(200, supplierDetailJson()),
      );
  }

  final RoutingHttpAdapter adapter = RoutingHttpAdapter();
  final Dio dio = createDio('http://api.test');

  late final SuppliersApi api = SuppliersApi(dio);

  List<Override> get overrides => [suppliersApiProvider.overrideWithValue(api)];
}
