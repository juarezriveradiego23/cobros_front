import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/catalog/data/catalog_api.dart';
import 'package:cobros_front/features/catalog/data/taxonomy_api.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';

const String _date = '2026-12-01T10:00:00.000Z';

/// Unidad `pza` tal como la manda la API.
Map<String, dynamic> unitJson({
  String id = 'unit-pza',
  String code = 'pza',
  String name = 'Pieza',
  bool allowsFraction = false,
  int precision = 0,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'symbol': code,
  'allowsFraction': allowsFraction,
  'precision': precision,
  'satUnitKey': 'H87',
  'isActive': true,
  'updatedAt': _date,
};

Map<String, dynamic> priceJson({
  String price = '99.90',
  String base = '86.12',
  String tax = '13.78',
  String taxProfile = 'IVA_16',
  String taxRate = '0.16',
}) => {
  'price': price,
  'base': base,
  'tax': tax,
  'taxProfile': taxProfile,
  'taxRate': taxRate,
  'validFrom': _date,
};

Map<String, dynamic> variantJson({
  String id = 'v-1',
  String productId = 'p-1',
  String name = 'Única',
  String sku = 'REF-600',
  bool isActive = true,
  Map<String, dynamic>? price,
  List<Map<String, dynamic>> attributes = const [],
  List<Map<String, dynamic>>? barcodes,
}) => {
  'id': id,
  'productId': productId,
  'name': name,
  'sku': sku,
  'attributes': attributes,
  'isActive': isActive,
  'price': price,
  'barcodes':
      barcodes ??
      [
        {
          'id': 'bc-1',
          'code': '7501055363063',
          'isPrimary': true,
          'source': 'captured',
          'createdAt': _date,
        },
      ],
  'createdAt': _date,
  'updatedAt': _date,
};

Map<String, dynamic> productJson({
  String id = 'p-1',
  String name = 'Refresco 600 ml',
  String? description = 'Botella de vidrio',
  Map<String, dynamic>? category = const {
    'id': 'cat-1',
    'name': 'Refrescos',
    'path': 'Bebidas › Refrescos',
  },
  Map<String, dynamic>? brand = const {'id': 'brand-1', 'name': 'Cola'},
  String taxProfile = 'IVA_16',
  String? satProductKey = '50202306',
  String? satUnitKey = 'H87',
  bool isActive = true,
  List<Map<String, dynamic>>? variants,
  List<Map<String, dynamic>> images = const [],
}) => {
  'id': id,
  'name': name,
  'description': description,
  'category': category,
  'brand': brand,
  'unit': {
    'id': 'unit-pza',
    'code': 'pza',
    'name': 'Pieza',
    'symbol': 'pza',
    'allowsFraction': false,
    'precision': 0,
  },
  'taxProfile': taxProfile,
  'satProductKey': satProductKey,
  'satUnitKey': satUnitKey,
  'isActive': isActive,
  'variants': variants ?? [variantJson(productId: id, price: priceJson())],
  'images': images,
  'createdAt': _date,
  'updatedAt': _date,
};

Map<String, dynamic> summaryJson({
  String id = 'p-1',
  String name = 'Refresco 600 ml',
  String? primarySku = 'REF-600',
  String? priceMin = '99.90',
  String? priceMax = '99.90',
  bool isActive = true,
}) => {
  'id': id,
  'name': name,
  'category': null,
  'brand': null,
  'unit': {'id': 'unit-pza', 'symbol': 'pza'},
  'taxProfile': 'IVA_16',
  'isActive': isActive,
  'variantCount': 1,
  'primarySku': primarySku,
  'priceMin': priceMin,
  'priceMax': priceMax,
  'unpricedVariants': priceMin == null ? 1 : 0,
  'primaryImageId': null,
  'updatedAt': _date,
};

ProductDetail sampleProduct({
  String id = 'p-1',
  String? description = 'Botella de vidrio',
  List<Map<String, dynamic>>? variants,
}) => ProductDetail.fromJson(
  productJson(id: id, description: description, variants: variants),
);

ProductSummary sampleSummary({
  String id = 'p-1',
  String name = 'Refresco 600 ml',
  String? priceMin = '99.90',
  String? priceMax = '99.90',
}) => ProductSummary.fromJson(
  summaryJson(id: id, name: name, priceMin: priceMin, priceMax: priceMax),
);

/// Llamada a [FakeCatalogApi.list].
typedef ListCall = ({
  String? search,
  String? categoryId,
  String? brandId,
  CatalogStatus status,
  int page,
  int pageSize,
});

/// API del catálogo en memoria.
class FakeCatalogApi implements CatalogApi {
  FakeCatalogApi({
    List<ProductSummary>? summaries,
    List<ProductDetail>? products,
    this.pageSize = 20,
  }) : summaries = summaries ?? [sampleSummary()],
       products = {
         for (final p in products ?? [sampleProduct()]) p.id: p,
       };

  final List<ProductSummary> summaries;
  final Map<String, ProductDetail> products;
  final int pageSize;

  /// Si no es `null`, las escrituras lo lanzan.
  Object? actionError;

  /// Resultado de [lookupBarcode] por código; si falta, 404 barcode_not_found.
  final Map<String, BarcodeLookup> lookups = {};

  final List<ListCall> listCalls = [];
  final List<String> lookedUp = [];
  final List<NewProduct> created = [];
  final List<(String, ProductChanges)> updates = [];
  final List<(String, NewVariant)> addedVariants = [];
  final List<(String, VariantChanges)> variantUpdates = [];
  final List<(String, Decimal)> prices = [];
  final List<(String, String)> addedBarcodes = [];
  final List<String> deactivated = [];

  /// Id del producto que devuelve [create].
  String createdId = 'p-new';

  /// Si no es `null`, responde [list] en lugar de [summaries] (por ejemplo,
  /// con un futuro pendiente para simular una red lenta).
  Future<ProductPage> Function(ListCall call)? onList;

  @override
  Future<ProductPage> list({
    String? search,
    String? categoryId,
    String? brandId,
    CatalogStatus status = CatalogStatus.active,
    int page = 1,
    int pageSize = 20,
  }) async {
    final ListCall call = (
      search: search,
      categoryId: categoryId,
      brandId: brandId,
      status: status,
      page: page,
      pageSize: pageSize,
    );
    listCalls.add(call);
    if (onList case final respond?) return respond(call);
    final start = (page - 1) * this.pageSize;
    return ProductPage(
      items: summaries.skip(start).take(this.pageSize).toList(),
      total: summaries.length,
      page: page,
      pageSize: this.pageSize,
    );
  }

  @override
  Future<ProductDetail> get(String id) async {
    final product = products[id];
    if (product == null) {
      throw const ApiError(statusCode: 404, errorCode: 'product_not_found');
    }
    return product;
  }

  @override
  Future<BarcodeLookup> lookupBarcode(String code) async {
    lookedUp.add(code);
    final result = lookups[code];
    if (result == null) {
      throw const ApiError(statusCode: 404, errorCode: 'barcode_not_found');
    }
    return result;
  }

  @override
  Future<ProductDetail> create(NewProduct product) async {
    created.add(product);
    _fail();
    final detail = sampleProduct(id: createdId);
    products[createdId] = detail;
    return detail;
  }

  @override
  Future<ProductDetail> update(String id, ProductChanges changes) async {
    updates.add((id, changes));
    _fail();
    return get(id);
  }

  @override
  Future<ProductDetail> deactivate(String id) async {
    _fail();
    deactivated.add(id);
    return get(id);
  }

  @override
  Future<ProductDetail> reactivate(String id) async {
    _fail();
    return get(id);
  }

  @override
  Future<Variant> addVariant(String productId, NewVariant variant) async {
    addedVariants.add((productId, variant));
    _fail();
    return Variant.fromJson(variantJson(id: 'v-new', productId: productId));
  }

  @override
  Future<Variant> updateVariant(String id, VariantChanges changes) async {
    variantUpdates.add((id, changes));
    _fail();
    return _variant(id);
  }

  @override
  Future<Variant> deactivateVariant(String id) async {
    _fail();
    return _variant(id);
  }

  @override
  Future<Variant> reactivateVariant(String id) async {
    _fail();
    return _variant(id);
  }

  @override
  Future<Variant> setPrice(String variantId, Decimal price) async {
    prices.add((variantId, price));
    _fail();
    return _variant(variantId);
  }

  @override
  Future<List<PriceHistoryEntry>> priceHistory(String variantId) async => [
    PriceHistoryEntry.fromJson({
      ...priceJson(),
      'id': 'ph-1',
      'reason': 'initial',
      'validTo': null,
      'createdBy': {'id': 'u-1', 'username': 'admin'},
    }),
  ];

  @override
  Future<Variant> addBarcode(
    String variantId,
    String code, {
    bool primary = false,
  }) async {
    addedBarcodes.add((variantId, code));
    _fail();
    return _variant(variantId);
  }

  @override
  Future<Variant> generateBarcode(String variantId) async {
    _fail();
    return _variant(variantId);
  }

  @override
  Future<Variant> setPrimaryBarcode(String variantId, String barcodeId) async {
    _fail();
    return _variant(variantId);
  }

  @override
  Future<Variant> removeBarcode(String variantId, String barcodeId) async {
    _fail();
    return _variant(variantId);
  }

  @override
  Future<ProductImageInfo> uploadImage(
    String productId,
    Uint8List bytes, {
    required String filename,
  }) async {
    _fail();
    return ProductImageInfo(
      id: 'img-new',
      contentType: 'image/jpeg',
      sizeBytes: bytes.length,
      position: 0,
      isPrimary: true,
      createdAt: DateTime.utc(2026, 12, 1),
    );
  }

  @override
  Future<Uint8List> imageBytes(String productId, String imageId) async =>
      Uint8List(0);

  @override
  Future<List<ProductImageInfo>> reorderImages(
    String productId,
    List<String> imageIds,
  ) async {
    _fail();
    return (await get(productId)).images;
  }

  @override
  Future<List<ProductImageInfo>> setPrimaryImage(
    String productId,
    String imageId,
  ) async {
    _fail();
    return (await get(productId)).images;
  }

  @override
  Future<List<ProductImageInfo>> removeImage(
    String productId,
    String imageId,
  ) async {
    _fail();
    return (await get(productId)).images;
  }

  Variant _variant(String id) => products.values
      .expand((p) => p.variants)
      .firstWhere(
        (v) => v.id == id,
        orElse: () => Variant.fromJson(variantJson(id: id)),
      );

  void _fail() {
    final error = actionError;
    if (error != null) throw error;
  }
}

/// Categorías, marcas y unidades en memoria.
class FakeTaxonomyApi implements TaxonomyApi {
  FakeTaxonomyApi({
    List<CategoryInfo>? categories,
    List<BrandInfo>? brands,
    List<UnitInfo>? units,
  }) : categoryList = categories ?? [_category],
       brandList = brands ?? [_brand],
       unitList =
           units ??
           [
             UnitInfo.fromJson(unitJson()),
             UnitInfo.fromJson(
               unitJson(
                 id: 'unit-kg',
                 code: 'kg',
                 name: 'Kilogramo',
                 allowsFraction: true,
                 precision: 3,
               ),
             ),
           ];

  static final _category = CategoryInfo(
    id: 'cat-1',
    name: 'Refrescos',
    path: 'Bebidas › Refrescos',
    depth: 2,
    parentId: 'cat-0',
    isActive: true,
    updatedAt: DateTime.utc(2026, 12, 1),
  );
  static final _brand = BrandInfo(
    id: 'brand-1',
    name: 'Cola',
    isActive: true,
    updatedAt: DateTime.utc(2026, 12, 1),
  );

  final List<CategoryInfo> categoryList;
  final List<BrandInfo> brandList;
  final List<UnitInfo> unitList;

  final List<String> createdBrands = [];
  final List<CatalogStatus> requestedStatuses = [];

  @override
  Future<List<CategoryInfo>> categories({
    CatalogStatus status = CatalogStatus.active,
  }) async {
    requestedStatuses.add(status);
    return categoryList;
  }

  @override
  Future<CategoryInfo> createCategory({
    required String name,
    String? parentId,
  }) async => _category;

  @override
  Future<CategoryInfo> updateCategory(
    String id, {
    String? name,
    String? parentId,
    bool clearParent = false,
  }) async => _category;

  @override
  Future<CategoryInfo> deactivateCategory(String id) async => _category;

  @override
  Future<CategoryInfo> reactivateCategory(String id) async => _category;

  @override
  Future<List<BrandInfo>> brands({
    CatalogStatus status = CatalogStatus.active,
  }) async {
    requestedStatuses.add(status);
    return brandList;
  }

  @override
  Future<BrandInfo> createBrand(String name) async {
    createdBrands.add(name);
    return _brand;
  }

  @override
  Future<BrandInfo> updateBrand(String id, String name) async => _brand;

  @override
  Future<BrandInfo> deactivateBrand(String id) async => _brand;

  @override
  Future<BrandInfo> reactivateBrand(String id) async => _brand;

  @override
  Future<List<UnitInfo>> units({
    CatalogStatus status = CatalogStatus.active,
  }) async {
    requestedStatuses.add(status);
    return unitList;
  }

  @override
  Future<UnitInfo> createUnit({
    required String code,
    required String name,
    required String symbol,
    required bool allowsFraction,
    required int precision,
    String? satUnitKey,
  }) async => unitList.first;

  @override
  Future<UnitInfo> updateUnit(
    String id, {
    String? name,
    String? symbol,
    bool? allowsFraction,
    int? precision,
    String? satUnitKey,
    bool clearSatUnitKey = false,
  }) async => unitList.first;

  @override
  Future<UnitInfo> deactivateUnit(String id) async => unitList.first;

  @override
  Future<UnitInfo> reactivateUnit(String id) async => unitList.first;
}
