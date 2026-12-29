import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/pos/data/pos_api.dart';
import 'package:cobros_front/features/pos/domain/payment_rules.dart';
import 'package:cobros_front/features/pos/domain/pos_models.dart';

final posApiProvider = Provider<PosApi>(
  (ref) => PosApi(ref.watch(dioProvider)),
);

/// Ajustes del POS y formas de pago activas.
class PosSetup {
  const PosSetup({required this.settings, required this.paymentMethods});

  final PosSettings settings;
  final List<PaymentMethodInfo> paymentMethods;

  /// Formas de pago que la app sabe capturar, en el orden de la API.
  List<PaymentMethod> get methods => [
    for (final m in paymentMethods)
      for (final known in PaymentMethod.values)
        if (known.apiValue == m.code) known,
  ];
}

/// `GET /pos/settings` + `GET /payment-methods`.
final posSettingsProvider = FutureProvider.autoDispose<PosSetup>((ref) async {
  final api = ref.watch(posApiProvider);
  final settings = await api.settings();
  final methods = await api.paymentMethods();
  return PosSetup(settings: settings, paymentMethods: methods);
});

/// Primera página (20) de la búsqueda por texto del POS. El texto llega ya
/// con el debounce del widget.
final posSearchProvider = FutureProvider.autoDispose
    .family<PosVariantPage, String>(
      (ref, text) => ref.watch(posApiProvider).search(search: text),
    );
