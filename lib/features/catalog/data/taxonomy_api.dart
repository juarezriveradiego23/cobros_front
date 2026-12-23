import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';

/// Categorías, marcas y unidades. Usa el Dio con `AuthInterceptor`; los
/// errores salen como [ApiError].
class TaxonomyApi {
  TaxonomyApi(this._dio);

  static const String categoriesPath = '/api/v1/categories';
  static const String brandsPath = '/api/v1/brands';
  static const String unitsPath = '/api/v1/units';

  final Dio _dio;

  // Categorías

  Future<List<CategoryInfo>> categories({
    CatalogStatus status = CatalogStatus.active,
  }) => _list(categoriesPath, status, CategoryInfo.fromJson);

  Future<CategoryInfo> createCategory({
    required String name,
    String? parentId,
  }) => _one(
    () =>
        _dio.post(categoriesPath, data: {'name': name, 'parentId': ?parentId}),
    CategoryInfo.fromJson,
  );

  /// [clearParent] la deja como raíz (`parentId: null`).
  Future<CategoryInfo> updateCategory(
    String id, {
    String? name,
    String? parentId,
    bool clearParent = false,
  }) => _one(
    () => _dio.patch(
      '$categoriesPath/$id',
      data: {
        'name': ?name,
        if (clearParent) 'parentId': null else 'parentId': ?parentId,
      },
    ),
    CategoryInfo.fromJson,
  );

  Future<CategoryInfo> deactivateCategory(String id) => _one(
    () => _dio.post('$categoriesPath/$id/deactivate'),
    CategoryInfo.fromJson,
  );

  Future<CategoryInfo> reactivateCategory(String id) => _one(
    () => _dio.post('$categoriesPath/$id/reactivate'),
    CategoryInfo.fromJson,
  );

  // Marcas

  Future<List<BrandInfo>> brands({
    CatalogStatus status = CatalogStatus.active,
  }) => _list(brandsPath, status, BrandInfo.fromJson);

  Future<BrandInfo> createBrand(String name) => _one(
    () => _dio.post(brandsPath, data: {'name': name}),
    BrandInfo.fromJson,
  );

  Future<BrandInfo> updateBrand(String id, String name) => _one(
    () => _dio.patch('$brandsPath/$id', data: {'name': name}),
    BrandInfo.fromJson,
  );

  Future<BrandInfo> deactivateBrand(String id) =>
      _one(() => _dio.post('$brandsPath/$id/deactivate'), BrandInfo.fromJson);

  Future<BrandInfo> reactivateBrand(String id) =>
      _one(() => _dio.post('$brandsPath/$id/reactivate'), BrandInfo.fromJson);

  // Unidades

  Future<List<UnitInfo>> units({CatalogStatus status = CatalogStatus.active}) =>
      _list(unitsPath, status, UnitInfo.fromJson);

  Future<UnitInfo> createUnit({
    required String code,
    required String name,
    required String symbol,
    required bool allowsFraction,
    required int precision,
    String? satUnitKey,
  }) => _one(
    () => _dio.post(
      unitsPath,
      data: {
        'code': code,
        'name': name,
        'symbol': symbol,
        'allowsFraction': allowsFraction,
        'precision': precision,
        'satUnitKey': ?satUnitKey,
      },
    ),
    UnitInfo.fromJson,
  );

  /// Solo los campos que no son `null`; [clearSatUnitKey] quita la clave SAT.
  Future<UnitInfo> updateUnit(
    String id, {
    String? name,
    String? symbol,
    bool? allowsFraction,
    int? precision,
    String? satUnitKey,
    bool clearSatUnitKey = false,
  }) => _one(
    () => _dio.patch(
      '$unitsPath/$id',
      data: {
        'name': ?name,
        'symbol': ?symbol,
        'allowsFraction': ?allowsFraction,
        'precision': ?precision,
        if (clearSatUnitKey) 'satUnitKey': null else 'satUnitKey': ?satUnitKey,
      },
    ),
    UnitInfo.fromJson,
  );

  Future<UnitInfo> deactivateUnit(String id) =>
      _one(() => _dio.post('$unitsPath/$id/deactivate'), UnitInfo.fromJson);

  Future<UnitInfo> reactivateUnit(String id) =>
      _one(() => _dio.post('$unitsPath/$id/reactivate'), UnitInfo.fromJson);

  Future<List<T>> _list<T>(
    String path,
    CatalogStatus status,
    T Function(Map<String, dynamic>) fromJson,
  ) => _call(() async {
    final response = await _dio.get<List<dynamic>>(
      path,
      queryParameters: {'status': status.apiValue},
    );
    return [
      for (final e in response.data!) fromJson(e as Map<String, dynamic>),
    ];
  });

  Future<T> _one<T>(
    Future<Response<Map<String, dynamic>>> Function() request,
    T Function(Map<String, dynamic>) fromJson,
  ) => _call(() async => fromJson((await request()).data!));

  static Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }
}
