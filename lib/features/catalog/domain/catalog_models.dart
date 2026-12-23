/// Modelos del catálogo (`/api/v1/products`, `/variants`, `/categories`,
/// `/brands`, `/units`). Dart puro. Los importes son [Decimal] leídos del
/// texto de la API; ningún modelo usa `double`.
library;

import 'package:decimal/decimal.dart';

import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/domain/tax.dart';

/// Filtro de estado de los listados (`status`).
enum CatalogStatus {
  active,
  inactive,
  all;

  String get apiValue => name;
}

class CategoryRef {
  const CategoryRef({required this.id, required this.name, required this.path});

  factory CategoryRef.fromJson(Map<String, dynamic> json) => CategoryRef(
    id: json['id'] as String,
    name: json['name'] as String,
    path: json['path'] as String,
  );

  final String id;
  final String name;

  /// Nombres de la raíz a la hoja unidos con `" › "`.
  final String path;
}

class BrandRef {
  const BrandRef({required this.id, required this.name});

  factory BrandRef.fromJson(Map<String, dynamic> json) =>
      BrandRef(id: json['id'] as String, name: json['name'] as String);

  final String id;
  final String name;
}

class UnitRef {
  const UnitRef({
    required this.id,
    required this.code,
    required this.name,
    required this.symbol,
    required this.allowsFraction,
    required this.precision,
  });

  factory UnitRef.fromJson(Map<String, dynamic> json) => UnitRef(
    id: json['id'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    symbol: json['symbol'] as String,
    allowsFraction: json['allowsFraction'] as bool,
    precision: json['precision'] as int,
  );

  final String id;
  final String code;
  final String name;
  final String symbol;
  final bool allowsFraction;

  /// Decimales de la cantidad: 0 sin fracción, 1–3 con fracción.
  final int precision;
}

/// `GET /units`.
class UnitInfo extends UnitRef {
  const UnitInfo({
    required super.id,
    required super.code,
    required super.name,
    required super.symbol,
    required super.allowsFraction,
    required super.precision,
    this.satUnitKey,
    required this.isActive,
    required this.updatedAt,
  });

  factory UnitInfo.fromJson(Map<String, dynamic> json) {
    final unit = UnitRef.fromJson(json);
    return UnitInfo(
      id: unit.id,
      code: unit.code,
      name: unit.name,
      symbol: unit.symbol,
      allowsFraction: unit.allowsFraction,
      precision: unit.precision,
      satUnitKey: json['satUnitKey'] as String?,
      isActive: json['isActive'] as bool,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  final String? satUnitKey;
  final bool isActive;
  final DateTime updatedAt;
}

/// `GET /categories` (orden por `path`).
class CategoryInfo {
  const CategoryInfo({
    required this.id,
    required this.name,
    this.parentId,
    required this.path,
    required this.depth,
    required this.isActive,
    required this.updatedAt,
  });

  factory CategoryInfo.fromJson(Map<String, dynamic> json) => CategoryInfo(
    id: json['id'] as String,
    name: json['name'] as String,
    parentId: json['parentId'] as String?,
    path: json['path'] as String,
    depth: json['depth'] as int,
    isActive: json['isActive'] as bool,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  final String id;
  final String name;
  final String? parentId;
  final String path;

  /// 1 a 3.
  final int depth;
  final bool isActive;
  final DateTime updatedAt;
}

/// `GET /brands` (orden por `name`).
class BrandInfo {
  const BrandInfo({
    required this.id,
    required this.name,
    required this.isActive,
    required this.updatedAt,
  });

  factory BrandInfo.fromJson(Map<String, dynamic> json) => BrandInfo(
    id: json['id'] as String,
    name: json['name'] as String,
    isActive: json['isActive'] as bool,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  final String id;
  final String name;
  final bool isActive;
  final DateTime updatedAt;
}

/// Precio vigente con el desglose que calculó la API.
class CurrentPrice {
  const CurrentPrice({
    required this.price,
    required this.base,
    required this.tax,
    required this.taxProfile,
    required this.taxRate,
    required this.validFrom,
  });

  factory CurrentPrice.fromJson(Map<String, dynamic> json) => CurrentPrice(
    price: moneyFromJson(json['price']),
    base: moneyFromJson(json['base']),
    tax: moneyFromJson(json['tax']),
    taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
    taxRate: Decimal.parse(json['taxRate'] as String),
    validFrom: DateTime.parse(json['validFrom'] as String),
  );

  /// IVA incluido.
  final Decimal price;
  final Decimal base;
  final Decimal tax;
  final TaxProfile taxProfile;

  /// `0.16`, `0.08`, `0.00`.
  final Decimal taxRate;
  final DateTime validFrom;
}

class VariantAttribute {
  const VariantAttribute({required this.name, required this.value});

  factory VariantAttribute.fromJson(Map<String, dynamic> json) =>
      VariantAttribute(
        name: json['name'] as String,
        value: json['value'] as String,
      );

  final String name;
  final String value;

  Map<String, dynamic> toJson() => {'name': name, 'value': value};

  @override
  bool operator ==(Object other) =>
      other is VariantAttribute && other.name == name && other.value == value;

  @override
  int get hashCode => Object.hash(name, value);
}

/// Código de barras de una variante (`BarcodeView` en la API; no se llama
/// `Barcode` para no chocar con el de `mobile_scanner`).
class BarcodeInfo {
  const BarcodeInfo({
    required this.id,
    required this.code,
    required this.isPrimary,
    required this.source,
    required this.createdAt,
  });

  factory BarcodeInfo.fromJson(Map<String, dynamic> json) => BarcodeInfo(
    id: json['id'] as String,
    code: json['code'] as String,
    isPrimary: json['isPrimary'] as bool,
    source: json['source'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  final String id;
  final String code;
  final bool isPrimary;

  /// `captured` o `generated`.
  final String source;
  final DateTime createdAt;

  bool get isGenerated => source == 'generated';
}

class Variant {
  const Variant({
    required this.id,
    required this.productId,
    required this.name,
    required this.sku,
    this.attributes = const [],
    required this.isActive,
    this.price,
    this.barcodes = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  factory Variant.fromJson(Map<String, dynamic> json) {
    final price = json['price'];
    return Variant(
      id: json['id'] as String,
      productId: json['productId'] as String,
      name: json['name'] as String,
      sku: json['sku'] as String,
      attributes: [
        for (final a in json['attributes'] as List<dynamic>)
          VariantAttribute.fromJson(a as Map<String, dynamic>),
      ],
      isActive: json['isActive'] as bool,
      price: price is Map<String, dynamic>
          ? CurrentPrice.fromJson(price)
          : null,
      barcodes: [
        for (final b in json['barcodes'] as List<dynamic>)
          BarcodeInfo.fromJson(b as Map<String, dynamic>),
      ],
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  final String id;
  final String productId;
  final String name;
  final String sku;
  final List<VariantAttribute> attributes;
  final bool isActive;

  /// `null` si la variante no tiene precio.
  final CurrentPrice? price;

  /// Principal primero.
  final List<BarcodeInfo> barcodes;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Imagen de un producto (`ProductImageView` en la API).
class ProductImageInfo {
  const ProductImageInfo({
    required this.id,
    required this.contentType,
    required this.sizeBytes,
    required this.position,
    required this.isPrimary,
    required this.createdAt,
  });

  factory ProductImageInfo.fromJson(Map<String, dynamic> json) =>
      ProductImageInfo(
        id: json['id'] as String,
        contentType: json['contentType'] as String,
        sizeBytes: json['sizeBytes'] as int,
        position: json['position'] as int,
        isPrimary: json['isPrimary'] as bool,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  final String id;
  final String contentType;
  final int sizeBytes;
  final int position;
  final bool isPrimary;
  final DateTime createdAt;
}

/// `GET /products/:id` y respuesta de alta, edición, baja y reactivación.
class ProductDetail {
  const ProductDetail({
    required this.id,
    required this.name,
    this.description,
    this.category,
    this.brand,
    required this.unit,
    required this.taxProfile,
    this.satProductKey,
    this.satUnitKey,
    required this.isActive,
    this.variants = const [],
    this.images = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProductDetail.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    final brand = json['brand'];
    return ProductDetail(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      category: category is Map<String, dynamic>
          ? CategoryRef.fromJson(category)
          : null,
      brand: brand is Map<String, dynamic> ? BrandRef.fromJson(brand) : null,
      unit: UnitRef.fromJson(json['unit'] as Map<String, dynamic>),
      taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
      satProductKey: json['satProductKey'] as String?,
      satUnitKey: json['satUnitKey'] as String?,
      isActive: json['isActive'] as bool,
      variants: [
        for (final v in json['variants'] as List<dynamic>)
          Variant.fromJson(v as Map<String, dynamic>),
      ],
      images: [
        for (final i in json['images'] as List<dynamic>)
          ProductImageInfo.fromJson(i as Map<String, dynamic>),
      ],
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  final String id;
  final String name;
  final String? description;
  final CategoryRef? category;
  final BrandRef? brand;
  final UnitRef unit;
  final TaxProfile taxProfile;
  final String? satProductKey;
  final String? satUnitKey;
  final bool isActive;

  /// Todas, por fecha de alta.
  final List<Variant> variants;

  /// Por `position`.
  final List<ProductImageInfo> images;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Variantes activas con precio (las que se recalculan al cambiar el IVA).
  int get pricedActiveVariants =>
      variants.where((v) => v.isActive && v.price != null).length;
}

/// Fila de `GET /products`.
class ProductSummary {
  const ProductSummary({
    required this.id,
    required this.name,
    this.category,
    this.brand,
    required this.unitId,
    required this.unitSymbol,
    required this.taxProfile,
    required this.isActive,
    required this.variantCount,
    this.primarySku,
    this.priceMin,
    this.priceMax,
    required this.unpricedVariants,
    this.primaryImageId,
    required this.updatedAt,
  });

  factory ProductSummary.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    final brand = json['brand'];
    final unit = json['unit'] as Map<String, dynamic>;
    final priceMin = json['priceMin'];
    final priceMax = json['priceMax'];
    return ProductSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      category: category is Map<String, dynamic>
          ? CategoryRef.fromJson(category)
          : null,
      brand: brand is Map<String, dynamic> ? BrandRef.fromJson(brand) : null,
      unitId: unit['id'] as String,
      unitSymbol: unit['symbol'] as String,
      taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
      isActive: json['isActive'] as bool,
      variantCount: json['variantCount'] as int,
      primarySku: json['primarySku'] as String?,
      priceMin: priceMin == null ? null : moneyFromJson(priceMin),
      priceMax: priceMax == null ? null : moneyFromJson(priceMax),
      unpricedVariants: json['unpricedVariants'] as int,
      primaryImageId: json['primaryImageId'] as String?,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  final String id;
  final String name;
  final CategoryRef? category;
  final BrandRef? brand;
  final String unitId;
  final String unitSymbol;
  final TaxProfile taxProfile;
  final bool isActive;

  /// Variantes activas.
  final int variantCount;
  final String? primarySku;

  /// Entre variantes activas con precio; `null` si ninguna tiene.
  final Decimal? priceMin;
  final Decimal? priceMax;
  final int unpricedVariants;
  final String? primaryImageId;
  final DateTime updatedAt;
}

/// Página de `GET /products`.
class ProductPage {
  const ProductPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  factory ProductPage.fromJson(Map<String, dynamic> json) => ProductPage(
    items: [
      for (final item in json['items'] as List<dynamic>)
        ProductSummary.fromJson(item as Map<String, dynamic>),
    ],
    total: json['total'] as int,
    page: json['page'] as int,
    pageSize: json['pageSize'] as int,
  );

  final List<ProductSummary> items;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => page * pageSize < total;
}

/// `GET /products/by-barcode/:code`.
class BarcodeLookup {
  const BarcodeLookup({
    required this.productId,
    required this.productName,
    required this.taxProfile,
    required this.unit,
    required this.variantId,
    required this.variantName,
    required this.sku,
    this.attributes = const [],
    required this.code,
    required this.isPrimary,
    this.price,
  });

  factory BarcodeLookup.fromJson(Map<String, dynamic> json) {
    final product = json['product'] as Map<String, dynamic>;
    final variant = json['variant'] as Map<String, dynamic>;
    final barcode = json['barcode'] as Map<String, dynamic>;
    final price = json['price'];
    return BarcodeLookup(
      productId: product['id'] as String,
      productName: product['name'] as String,
      taxProfile: TaxProfile.fromApi(product['taxProfile'] as String),
      unit: UnitRef.fromJson(product['unit'] as Map<String, dynamic>),
      variantId: variant['id'] as String,
      variantName: variant['name'] as String,
      sku: variant['sku'] as String,
      attributes: [
        for (final a in variant['attributes'] as List<dynamic>)
          VariantAttribute.fromJson(a as Map<String, dynamic>),
      ],
      code: barcode['code'] as String,
      isPrimary: barcode['isPrimary'] as bool,
      price: price is Map<String, dynamic>
          ? CurrentPrice.fromJson(price)
          : null,
    );
  }

  final String productId;
  final String productName;
  final TaxProfile taxProfile;
  final UnitRef unit;
  final String variantId;
  final String variantName;
  final String sku;
  final List<VariantAttribute> attributes;
  final String code;
  final bool isPrimary;
  final CurrentPrice? price;
}

/// Fila de `GET /variants/:id/prices` (más reciente primero).
class PriceHistoryEntry {
  const PriceHistoryEntry({
    required this.id,
    required this.price,
    required this.base,
    required this.tax,
    required this.taxProfile,
    required this.taxRate,
    required this.reason,
    required this.validFrom,
    this.validTo,
    this.createdByUsername,
  });

  factory PriceHistoryEntry.fromJson(Map<String, dynamic> json) {
    final createdBy = json['createdBy'];
    final validTo = json['validTo'];
    return PriceHistoryEntry(
      id: json['id'] as String,
      price: moneyFromJson(json['price']),
      base: moneyFromJson(json['base']),
      tax: moneyFromJson(json['tax']),
      taxProfile: TaxProfile.fromApi(json['taxProfile'] as String),
      taxRate: Decimal.parse(json['taxRate'] as String),
      reason: json['reason'] as String,
      validFrom: DateTime.parse(json['validFrom'] as String),
      validTo: validTo is String ? DateTime.parse(validTo) : null,
      createdByUsername: createdBy is Map<String, dynamic>
          ? createdBy['username'] as String
          : null,
    );
  }

  final String id;
  final Decimal price;
  final Decimal base;
  final Decimal tax;
  final TaxProfile taxProfile;
  final Decimal taxRate;

  /// `initial`, `price_changed` o `tax_profile_changed`.
  final String reason;
  final DateTime validFrom;

  /// `null` en el precio vigente.
  final DateTime? validTo;

  /// `null` si lo creó el seed.
  final String? createdByUsername;

  String get reasonLabel => switch (reason) {
    'initial' => 'Precio inicial',
    'price_changed' => 'Cambio de precio',
    'tax_profile_changed' => 'Cambio de perfil de IVA',
    _ => reason,
  };
}

/// Variante del alta (`POST /products` y `POST /products/:id/variants`).
/// [price] es `null` si el usuario no tiene `prices.update`: así la API no
/// responde 403.
class NewVariant {
  const NewVariant({
    this.name,
    this.sku,
    this.attributes = const [],
    this.price,
    this.barcodes = const [],
    this.generateBarcode = false,
  });

  /// `null`: la API pone el nombre por defecto.
  final String? name;

  /// `null`: la API genera el SKU.
  final String? sku;
  final List<VariantAttribute> attributes;
  final Decimal? price;

  /// El primero queda principal.
  final List<String> barcodes;
  final bool generateBarcode;

  Map<String, dynamic> toJson() => {
    'name': ?name,
    'sku': ?sku,
    if (attributes.isNotEmpty)
      'attributes': [for (final a in attributes) a.toJson()],
    'price': ?price?.toStringAsFixed(2),
    if (barcodes.isNotEmpty) 'barcodes': barcodes,
    if (generateBarcode) 'generateBarcode': true,
  };
}

/// Alta de producto (`POST /products`). [taxProfile] es `null` sin
/// `prices.update` (la API usa `IVA_16`).
class NewProduct {
  const NewProduct({
    required this.name,
    this.description,
    required this.unitId,
    this.categoryId,
    this.brandId,
    this.taxProfile,
    this.satProductKey,
    this.satUnitKey,
    this.variants = const [],
  });

  final String name;
  final String? description;
  final String unitId;
  final String? categoryId;
  final String? brandId;
  final TaxProfile? taxProfile;
  final String? satProductKey;
  final String? satUnitKey;
  final List<NewVariant> variants;

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': ?description,
    'unitId': unitId,
    'categoryId': ?categoryId,
    'brandId': ?brandId,
    'taxProfile': ?taxProfile?.apiValue,
    'satProductKey': ?satProductKey,
    'satUnitKey': ?satUnitKey,
    if (variants.isNotEmpty) 'variants': [for (final v in variants) v.toJson()],
  };
}

/// Datos generales tal como están en el formulario. `categoryId`/`brandId`
/// `null` = "Sin categoría"/"Sin marca"; los textos van sin recortar.
class ProductFormValues {
  const ProductFormValues({
    required this.name,
    this.description = '',
    required this.unitId,
    this.categoryId,
    this.brandId,
    this.taxProfile = TaxProfile.iva16,
    this.satProductKey = '',
    this.satUnitKey = '',
  });

  final String name;
  final String description;
  final String unitId;
  final String? categoryId;
  final String? brandId;
  final TaxProfile taxProfile;
  final String satProductKey;
  final String satUnitKey;
}

/// Solo los campos que cambiaron respecto del ProductDetail cargado.
/// `clear*` = mandar null explícito (quitar el valor).
class ProductChanges {
  const ProductChanges({
    this.name,
    this.description,
    this.clearDescription = false,
    this.unitId,
    this.categoryId,
    this.clearCategory = false,
    this.brandId,
    this.clearBrand = false,
    this.taxProfile,
    this.satProductKey,
    this.clearSatProductKey = false,
    this.satUnitKey,
    this.clearSatUnitKey = false,
  });

  /// Compara el formulario contra el detalle. `canChangePrices` = user.can('prices.update').
  factory ProductChanges.diff(
    ProductDetail before,
    ProductFormValues form, {
    required bool canChangePrices,
  }) {
    final name = form.name.trim();
    final description = form.description.trim();
    final satProductKey = form.satProductKey.trim();
    final satUnitKey = form.satUnitKey.trim().toUpperCase();

    String? changed(String value, String? previous) =>
        value.isEmpty || value == previous ? null : value;
    bool cleared(String value, String? previous) =>
        value.isEmpty && previous != null;

    return ProductChanges(
      name: name == before.name ? null : name,
      description: changed(description, before.description),
      clearDescription: cleared(description, before.description),
      unitId: form.unitId == before.unit.id ? null : form.unitId,
      categoryId: form.categoryId == before.category?.id
          ? null
          : form.categoryId,
      clearCategory: form.categoryId == null && before.category != null,
      brandId: form.brandId == before.brand?.id ? null : form.brandId,
      clearBrand: form.brandId == null && before.brand != null,
      taxProfile: canChangePrices && form.taxProfile != before.taxProfile
          ? form.taxProfile
          : null,
      satProductKey: changed(satProductKey, before.satProductKey),
      clearSatProductKey: cleared(satProductKey, before.satProductKey),
      satUnitKey: changed(satUnitKey, before.satUnitKey),
      clearSatUnitKey: cleared(satUnitKey, before.satUnitKey),
    );
  }

  final String? name;
  final String? description;
  final bool clearDescription;
  final String? unitId;
  final String? categoryId;
  final bool clearCategory;
  final String? brandId;
  final bool clearBrand;
  final TaxProfile? taxProfile;
  final String? satProductKey;
  final bool clearSatProductKey;
  final String? satUnitKey;
  final bool clearSatUnitKey;

  bool get isEmpty => toJson().isEmpty;

  Map<String, dynamic> toJson() => {
    'name': ?name,
    if (clearDescription) 'description': null else 'description': ?description,
    'unitId': ?unitId,
    if (clearCategory) 'categoryId': null else 'categoryId': ?categoryId,
    if (clearBrand) 'brandId': null else 'brandId': ?brandId,
    'taxProfile': ?taxProfile?.apiValue,
    if (clearSatProductKey)
      'satProductKey': null
    else
      'satProductKey': ?satProductKey,
    if (clearSatUnitKey) 'satUnitKey': null else 'satUnitKey': ?satUnitKey,
  };
}

/// Cambios de `PATCH /variants/:id`: solo los campos que no son `null`.
/// `attributes: []` quita todos.
class VariantChanges {
  const VariantChanges({this.name, this.sku, this.attributes});

  /// Compara lo capturado contra la variante cargada (textos tras `trim`).
  factory VariantChanges.diff(
    Variant before, {
    required String name,
    required String sku,
    required List<VariantAttribute> attributes,
  }) {
    final newName = name.trim();
    final newSku = sku.trim();
    final sameAttributes =
        attributes.length == before.attributes.length &&
        [
          for (var i = 0; i < attributes.length; i++)
            attributes[i] == before.attributes[i],
        ].every((same) => same);
    return VariantChanges(
      name: newName.isEmpty || newName == before.name ? null : newName,
      sku: newSku.isEmpty || newSku == before.sku ? null : newSku,
      attributes: sameAttributes ? null : attributes,
    );
  }

  final String? name;
  final String? sku;
  final List<VariantAttribute>? attributes;

  bool get isEmpty => toJson().isEmpty;

  Map<String, dynamic> toJson() => {
    'name': ?name,
    'sku': ?sku,
    if (attributes != null)
      'attributes': [for (final a in attributes!) a.toJson()],
  };
}
