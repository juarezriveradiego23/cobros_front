import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/core/network/dio_factory.dart';
import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/catalog/data/catalog_api.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';

import '../../helpers/fake_catalog_api.dart';
import '../../helpers/routing_http_adapter.dart';

const _products = '/api/v1/products';

void main() {
  late RoutingHttpAdapter adapter;
  late CatalogApi api;

  setUp(() {
    adapter = RoutingHttpAdapter();
    api = CatalogApi(createDio('http://api.test')..httpClientAdapter = adapter);
  });

  test(
    'list manda search, categoryId, brandId, status, page y pageSize',
    () async {
      adapter.on(
        'GET',
        _products,
        (_) => FakeResponse(200, {
          'items': [summaryJson(priceMin: '149.00', priceMax: '159.00')],
          'total': 21,
          'page': 2,
          'pageSize': 20,
        }),
      );

      final page = await api.list(
        search: 'cola',
        categoryId: 'cat-1',
        brandId: 'brand-1',
        status: CatalogStatus.all,
        page: 2,
      );

      expect(adapter.last('GET', _products).uri.queryParameters, {
        'search': 'cola',
        'categoryId': 'cat-1',
        'brandId': 'brand-1',
        'status': 'all',
        'page': '2',
        'pageSize': '20',
      });
      expect(page.total, 21);
      expect(page.hasMore, isFalse);
      final item = page.items.single;
      expect(item.priceMin, isA<Decimal>());
      expect(item.priceMin, Decimal.parse('149.00'));
      expect(item.priceMax, Decimal.parse('159.00'));
    },
  );

  test('list sin búsqueda no manda search ni filtros vacíos', () async {
    adapter.on(
      'GET',
      _products,
      (_) => const FakeResponse(200, {
        'items': [],
        'total': 0,
        'page': 1,
        'pageSize': 20,
      }),
    );

    await api.list(search: '');

    expect(adapter.last('GET', _products).uri.queryParameters, {
      'status': 'active',
      'page': '1',
      'pageSize': '20',
    });
  });

  test('el detalle lee importes y tasa como Decimal', () async {
    adapter.on(
      'GET',
      '$_products/p-1',
      (_) => FakeResponse(200, productJson()),
    );

    final product = await api.get('p-1');

    final price = product.variants.single.price!;
    expect(price.price, Decimal.parse('99.90'));
    expect(price.base, Decimal.parse('86.12'));
    expect(price.tax, Decimal.parse('13.78'));
    expect(price.taxRate, Decimal.parse('0.16'));
    expect(price.taxProfile, TaxProfile.iva16);
    expect(product.variants.single.barcodes.single, isA<BarcodeInfo>());
  });

  test('create sin prices.update no manda taxProfile ni price', () async {
    adapter.on('POST', _products, (_) => FakeResponse(201, productJson()));

    await api.create(
      const NewProduct(
        name: 'Clavos',
        unitId: 'unit-pza',
        variants: [
          NewVariant(sku: 'CLA-1', barcodes: ['12345678']),
        ],
      ),
    );

    final body = adapter.last('POST', _products).data as Map<String, dynamic>;
    expect(body, {
      'name': 'Clavos',
      'unitId': 'unit-pza',
      'variants': [
        {
          'sku': 'CLA-1',
          'barcodes': ['12345678'],
        },
      ],
    });
  });

  test('create con precio lo manda como texto con 2 decimales', () async {
    adapter.on('POST', _products, (_) => FakeResponse(201, productJson()));

    await api.create(
      NewProduct(
        name: 'Clavos',
        unitId: 'unit-pza',
        taxProfile: TaxProfile.iva8,
        variants: [NewVariant(price: Decimal.parse('25.5'))],
      ),
    );

    final body = adapter.last('POST', _products).data as Map<String, dynamic>;
    expect(body['taxProfile'], 'IVA_8');
    expect((body['variants'] as List).single, {'price': '25.50'});
  });

  test('uploadImage manda multipart con el campo file', () async {
    adapter.on(
      'POST',
      '$_products/p-1/images',
      (_) => const FakeResponse(201, {
        'id': 'img-1',
        'contentType': 'image/png',
        'sizeBytes': 4,
        'position': 0,
        'isPrimary': true,
        'createdAt': '2026-12-01T10:00:00.000Z',
      }),
    );

    final image = await api.uploadImage(
      'p-1',
      Uint8List.fromList([1, 2, 3, 4]),
      filename: 'imagen.png',
    );

    final request = adapter.last('POST', '$_products/p-1/images');
    final form = request.data as FormData;
    expect(form.fields, isEmpty);
    expect(form.files.single.key, 'file');
    expect(form.files.single.value.filename, 'imagen.png');
    expect(request.sendTimeout, CatalogApi.uploadSendTimeout);
    expect(image.isPrimary, isTrue);
  });

  for (final code in ['sku_taken', 'barcode_taken']) {
    test('409 $code llega como ApiError con su mensaje', () async {
      adapter.on(
        'POST',
        _products,
        (_) => FakeResponse(409, {
          'statusCode': 409,
          'message': 'conflicto',
          'errorCode': code,
        }),
      );

      final error = await api
          .create(const NewProduct(name: 'X', unitId: 'unit-pza'))
          .then<ApiError?>((_) => null, onError: (Object e) => e as ApiError);

      expect(error!.statusCode, 409);
      expect(error.errorCode, code);
      expect(AuthFailure.from(error).message, AuthFailure.messages[code]);
    });
  }

  test('413 image_too_large muestra el máximo que manda la API', () {
    const error = ApiError(
      statusCode: 413,
      errorCode: 'image_too_large',
      messages: ['La imagen supera el máximo de 8 MB'],
    );
    expect(
      AuthFailure.from(error).message,
      'La imagen supera el máximo de 8 MB.',
    );
  });

  test('PATCH con clearCategory manda categoryId: null', () async {
    adapter.on(
      'PATCH',
      '$_products/p-1',
      (_) => FakeResponse(200, productJson(category: null)),
    );

    await api.update('p-1', const ProductChanges(clearCategory: true));

    expect(adapter.last('PATCH', '$_products/p-1').data, {'categoryId': null});
  });

  test('PATCH sin cambio de perfil no incluye taxProfile', () async {
    adapter.on(
      'PATCH',
      '$_products/p-1',
      (_) => FakeResponse(200, productJson()),
    );
    final before = sampleProduct();
    final changes = ProductChanges.diff(
      before,
      ProductFormValues(
        name: 'Refresco 600 ml retornable',
        description: before.description!,
        unitId: before.unit.id,
        categoryId: before.category?.id,
        brandId: before.brand?.id,
        taxProfile: before.taxProfile,
        satProductKey: before.satProductKey!,
        satUnitKey: before.satUnitKey!,
      ),
      canChangePrices: true,
    );

    await api.update('p-1', changes);

    expect(adapter.last('PATCH', '$_products/p-1').data, {
      'name': 'Refresco 600 ml retornable',
    });
  });

  test('lookupBarcode codifica el código en la ruta', () async {
    adapter.on(
      'GET',
      '$_products/by-barcode/A%2FB',
      (_) => const FakeResponse(404, {
        'statusCode': 404,
        'message': 'No hay un producto activo con ese código',
        'errorCode': 'barcode_not_found',
      }),
    );

    final error = await api
        .lookupBarcode('A/B')
        .then<ApiError?>((_) => null, onError: (Object e) => e as ApiError);

    expect(error!.errorCode, 'barcode_not_found');
    expect(
      adapter.requests.single.uri.toString(),
      endsWith('/by-barcode/A%2FB'),
    );
  });

  test('setPrice manda el precio como texto', () async {
    adapter.on(
      'PUT',
      '/api/v1/variants/v-1/price',
      (_) => FakeResponse(200, variantJson(price: priceJson())),
    );

    await api.setPrice('v-1', Decimal.parse('109.9'));

    expect(adapter.last('PUT', '/api/v1/variants/v-1/price').data, {
      'price': '109.90',
    });
  });
}
