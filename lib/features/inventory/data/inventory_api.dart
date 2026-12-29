import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import 'package:cobros_front/core/network/api_error.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/inventory/domain/quantity.dart';

/// Tiempo de respuesta de los comandos que mueven existencias (aplicar,
/// enviar, recibir): esperan bloqueos de saldo.
const Duration inventoryCommandReceiveTimeout = Duration(seconds: 30);

/// Opciones de un comando con su clave de idempotencia.
Options idempotentOptions(String idempotencyKey) => Options(
  headers: {'Idempotency-Key': idempotencyKey},
  receiveTimeout: inventoryCommandReceiveTimeout,
);

/// Ejecuta una petición y convierte el [DioException] en [ApiError].
Future<T> inventoryCall<T>(Future<T> Function() request) async {
  try {
    return await request();
  } on DioException catch (e) {
    throw ApiError.fromDio(e);
  }
}

/// Existencias, buscador de variantes, kardex y mínimos. Usa el Dio con
/// `AuthInterceptor`; los errores salen como [ApiError].
class InventoryApi {
  InventoryApi(this._dio);

  static const String basePath = '/api/v1/inventory';

  final Dio _dio;

  Future<StockPage> stock({
    String? warehouseId,
    String? search,
    bool belowMinimum = false,
    bool nonZero = false,
    bool negative = false,
    bool costPending = false,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$basePath/stock',
      queryParameters: {
        'warehouseId': ?warehouseId,
        if (search != null && search.isNotEmpty) 'search': search,
        if (belowMinimum) 'belowMinimum': 'true',
        if (nonZero) 'nonZero': 'true',
        if (negative) 'negative': 'true',
        if (costPending) 'costPending': 'true',
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, StockRow.fromJson);
  });

  Future<VariantStock> variantStock(String variantId) =>
      inventoryCall(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '$basePath/variants/$variantId/stock',
        );
        return VariantStock.fromJson(response.data!);
      });

  Future<ProductStock> productStock(String productId) =>
      inventoryCall(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '$basePath/products/$productId/stock',
        );
        return ProductStock.fromJson(response.data!);
      });

  /// Variantes con su existencia en [warehouseId] (cero si no hay fila).
  Future<VariantOptionPage> variantOptions(
    String warehouseId, {
    String? search,
    bool includeInactive = false,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$basePath/warehouses/$warehouseId/variants',
      queryParameters: {
        if (search != null && search.isNotEmpty) 'search': search,
        if (includeInactive) 'includeInactive': 'true',
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, VariantOption.fromJson);
  });

  /// [from] y [to] salen de [dayRangeToQuery].
  Future<KardexPage> kardex(
    String variantId,
    String warehouseId, {
    String? from,
    String? to,
    List<MovementType> types = const [],
    bool descending = false,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$basePath/variants/$variantId/warehouses/$warehouseId/kardex',
      queryParameters: {
        'from': ?from,
        'to': ?to,
        if (types.isNotEmpty) 'types': types.map((t) => t.apiValue).join(','),
        'order': descending ? 'desc' : 'asc',
        'page': page,
        'pageSize': pageSize,
      },
    );
    return KardexPage.fromJson(response.data!);
  });

  /// [value] `null` quita el mínimo.
  Future<StockEntry> setMinimum(
    String variantId,
    String warehouseId,
    Decimal? value,
    int precision,
  ) => inventoryCall(() async {
    final response = await _dio.put<Map<String, dynamic>>(
      '$basePath/variants/$variantId/warehouses/$warehouseId/minimum',
      data: {
        'minimumQuantity': value == null
            ? null
            : quantityToJson(value, precision),
      },
    );
    return StockEntry.fromJson(response.data!);
  });
}
