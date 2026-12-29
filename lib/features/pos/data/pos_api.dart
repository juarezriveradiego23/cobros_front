import 'package:dio/dio.dart';

import 'package:cobros_front/features/inventory/data/inventory_api.dart';
import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/pos/domain/cart.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';

/// Máximo de caracteres de `search` que acepta la API.
const int posSearchMaxLength = 60;

/// Ajustes, formas de pago, búsqueda y cotización del POS. Los errores salen
/// como `ApiError`.
class PosApi {
  PosApi(this._dio);

  static const String path = '/api/v1/pos';
  static const String paymentMethodsPath = '/api/v1/payment-methods';

  final Dio _dio;

  Future<PosSettings> settings() => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>('$path/settings');
    return PosSettings.fromJson(response.data!);
  });

  Future<List<PaymentMethodInfo>> paymentMethods() => inventoryCall(() async {
    final response = await _dio.get<List<dynamic>>(paymentMethodsPath);
    return [
      for (final m in response.data!)
        PaymentMethodInfo.fromJson(m as Map<String, dynamic>),
    ];
  });

  /// Variantes activas con precio vigente y existencia en el almacén de la
  /// sesión. [search] se recorta y se corta a 60 caracteres; vacío se omite.
  Future<PosVariantPage> search({
    String? search,
    int page = 1,
    int pageSize = 20,
  }) => inventoryCall(() async {
    var text = search?.trim() ?? '';
    if (text.length > posSearchMaxLength) {
      text = text.substring(0, posSearchMaxLength).trim();
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '$path/variants',
      queryParameters: {
        if (text.isNotEmpty) 'search': text,
        'page': page,
        'pageSize': pageSize,
      },
    );
    return InventoryPage.fromJson(response.data!, PosVariant.fromJson);
  });

  /// Código de barras exacto o SKU exacto; 404 `variant_not_found` si no hay.
  Future<PosVariant> byCode(String code) => inventoryCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$path/variants/by-code/${Uri.encodeComponent(code.trim())}',
    );
    return PosVariant.fromJson(response.data!);
  });

  /// Cotización del carrito (sin escrituras).
  Future<Quote> quote(Cart cart) => inventoryCall(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '$path/quote',
      data: cartRequestJson(cart),
    );
    return Quote.fromJson(response.data!);
  });
}
