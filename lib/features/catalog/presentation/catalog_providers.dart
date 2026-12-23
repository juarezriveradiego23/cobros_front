import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/catalog/data/catalog_api.dart';
import 'package:cobros_front/features/catalog/data/taxonomy_api.dart';
import 'package:cobros_front/features/catalog/domain/catalog_models.dart';

final catalogApiProvider = Provider<CatalogApi>(
  (ref) => CatalogApi(ref.watch(dioProvider)),
);

final taxonomyApiProvider = Provider<TaxonomyApi>(
  (ref) => TaxonomyApi(ref.watch(dioProvider)),
);

final productDetailProvider = FutureProvider.autoDispose
    .family<ProductDetail, String>(
      (ref, id) => ref.watch(catalogApiProvider).get(id),
    );

/// Historial de precios de una variante.
final priceHistoryProvider = FutureProvider.autoDispose
    .family<List<PriceHistoryEntry>, String>(
      (ref, variantId) => ref.watch(catalogApiProvider).priceHistory(variantId),
    );

/// Unidades activas para el formulario de producto.
final activeUnitsProvider = FutureProvider.autoDispose<List<UnitInfo>>(
  (ref) => ref.watch(taxonomyApiProvider).units(),
);

/// Categorías activas para el formulario y el filtro de la lista.
final activeCategoriesProvider = FutureProvider.autoDispose<List<CategoryInfo>>(
  (ref) => ref.watch(taxonomyApiProvider).categories(),
);

/// Marcas activas para el formulario y el filtro de la lista.
final activeBrandsProvider = FutureProvider.autoDispose<List<BrandInfo>>(
  (ref) => ref.watch(taxonomyApiProvider).brands(),
);

/// Bytes de una imagen. Sin `keepAlive`: se conservan mientras algún widget
/// los observa y se liberan al salir del detalle; en web la caché HTTP del
/// navegador cubre las visitas repetidas.
final productImageBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, ({String productId, String imageId})>(
      (ref, key) =>
          ref.watch(catalogApiProvider).imageBytes(key.productId, key.imageId),
    );
