import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';

/// Productos, variantes, precios, códigos de barras e imágenes. Usa el Dio con
/// `AuthInterceptor`; los errores salen como [ApiError].
class CatalogApi {
  CatalogApi(this._dio);

  static const String productsPath = '/api/v1/products';
  static const String variantsPath = '/api/v1/variants';

  static const Duration uploadSendTimeout = Duration(seconds: 60);
  static const Duration imageReceiveTimeout = Duration(seconds: 30);

  final Dio _dio;

  Future<ProductPage> list({
    String? search,
    String? categoryId,
    String? brandId,
    CatalogStatus status = CatalogStatus.active,
    int page = 1,
    int pageSize = 20,
  }) => _call(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      productsPath,
      queryParameters: {
        if (search != null && search.isNotEmpty) 'search': search,
        'categoryId': ?categoryId,
        'brandId': ?brandId,
        'status': status.apiValue,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return ProductPage.fromJson(response.data!);
  });

  Future<ProductDetail> get(String id) =>
      _product(() => _dio.get('$productsPath/$id'));

  Future<BarcodeLookup> lookupBarcode(String code) => _call(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$productsPath/by-barcode/${Uri.encodeComponent(code)}',
    );
    return BarcodeLookup.fromJson(response.data!);
  });

  Future<ProductDetail> create(NewProduct product) =>
      _product(() => _dio.post(productsPath, data: product.toJson()));

  Future<ProductDetail> update(String id, ProductChanges changes) =>
      _product(() => _dio.patch('$productsPath/$id', data: changes.toJson()));

  Future<ProductDetail> deactivate(String id) =>
      _product(() => _dio.post('$productsPath/$id/deactivate'));

  Future<ProductDetail> reactivate(String id) =>
      _product(() => _dio.post('$productsPath/$id/reactivate'));

  Future<Variant> addVariant(String productId, NewVariant variant) => _variant(
    () =>
        _dio.post('$productsPath/$productId/variants', data: variant.toJson()),
  );

  Future<Variant> updateVariant(String id, VariantChanges changes) =>
      _variant(() => _dio.patch('$variantsPath/$id', data: changes.toJson()));

  Future<Variant> deactivateVariant(String id) =>
      _variant(() => _dio.post('$variantsPath/$id/deactivate'));

  Future<Variant> reactivateVariant(String id) =>
      _variant(() => _dio.post('$variantsPath/$id/reactivate'));

  /// Precio con IVA incluido.
  Future<Variant> setPrice(String variantId, Decimal price) => _variant(
    () => _dio.put(
      '$variantsPath/$variantId/price',
      data: {'price': moneyToJson(price)},
    ),
  );

  Future<List<PriceHistoryEntry>> priceHistory(String variantId) =>
      _call(() async {
        final response = await _dio.get<List<dynamic>>(
          '$variantsPath/$variantId/prices',
        );
        return [
          for (final e in response.data!)
            PriceHistoryEntry.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<Variant> addBarcode(
    String variantId,
    String code, {
    bool primary = false,
  }) => _variant(
    () => _dio.post(
      '$variantsPath/$variantId/barcodes',
      data: {'code': code, if (primary) 'isPrimary': true},
    ),
  );

  Future<Variant> generateBarcode(String variantId) =>
      _variant(() => _dio.post('$variantsPath/$variantId/barcodes/generate'));

  Future<Variant> setPrimaryBarcode(String variantId, String barcodeId) =>
      _variant(
        () => _dio.post('$variantsPath/$variantId/barcodes/$barcodeId/primary'),
      );

  Future<Variant> removeBarcode(String variantId, String barcodeId) => _variant(
    () => _dio.delete('$variantsPath/$variantId/barcodes/$barcodeId'),
  );

  /// Sube una imagen (JPEG, PNG o WebP ≤ `IMAGE_MAX_BYTES` de la API, 5 MB por
  /// defecto). [filename] es `imagen.<ext>`;
  /// el servidor lo ignora y detecta el tipo por la firma.
  Future<ProductImageInfo> uploadImage(
    String productId,
    Uint8List bytes, {
    required String filename,
  }) => _call(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$productsPath/$productId/images',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
      options: Options(
        sendTimeout: uploadSendTimeout,
        receiveTimeout: imageReceiveTimeout,
      ),
    );
    return ProductImageInfo.fromJson(response.data!);
  });

  /// Bytes de la imagen (el endpoint exige el token, así que no sirve una URL).
  Future<Uint8List> imageBytes(String productId, String imageId) =>
      _call(() async {
        final response = await _dio.get<List<int>>(
          '$productsPath/$productId/images/$imageId/content',
          options: Options(
            responseType: ResponseType.bytes,
            receiveTimeout: imageReceiveTimeout,
          ),
        );
        return Uint8List.fromList(response.data!);
      });

  Future<List<ProductImageInfo>> reorderImages(
    String productId,
    List<String> imageIds,
  ) => _images(
    () => _dio.put(
      '$productsPath/$productId/images/order',
      data: {'imageIds': imageIds},
    ),
  );

  Future<List<ProductImageInfo>> setPrimaryImage(
    String productId,
    String imageId,
  ) => _images(
    () => _dio.post('$productsPath/$productId/images/$imageId/primary'),
  );

  Future<List<ProductImageInfo>> removeImage(
    String productId,
    String imageId,
  ) => _images(() => _dio.delete('$productsPath/$productId/images/$imageId'));

  Future<ProductDetail> _product(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => _call(() async => ProductDetail.fromJson((await request()).data!));

  Future<Variant> _variant(
    Future<Response<Map<String, dynamic>>> Function() request,
  ) => _call(() async => Variant.fromJson((await request()).data!));

  Future<List<ProductImageInfo>> _images(
    Future<Response<List<dynamic>>> Function() request,
  ) => _call(() async {
    final response = await request();
    return [
      for (final i in response.data!)
        ProductImageInfo.fromJson(i as Map<String, dynamic>),
    ];
  });

  static Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}
