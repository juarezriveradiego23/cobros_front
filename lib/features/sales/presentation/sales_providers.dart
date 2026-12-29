import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/sales/data/payments_api.dart';
import 'package:cobros_front/features/sales/data/refunds_api.dart';
import 'package:cobros_front/features/sales/data/sales_api.dart';
import 'package:cobros_front/features/sales/data/ticket_settings_api.dart';
import 'package:cobros_front/features/sales/domain/sale_models.dart';

final salesApiProvider = Provider<SalesApi>(
  (ref) => SalesApi(ref.watch(dioProvider)),
);

final paymentsApiProvider = Provider<PaymentsApi>(
  (ref) => PaymentsApi(ref.watch(dioProvider)),
);

final refundsApiProvider = Provider<RefundsApi>(
  (ref) => RefundsApi(ref.watch(dioProvider)),
);

final ticketSettingsApiProvider = Provider<TicketSettingsApi>(
  (ref) => TicketSettingsApi(ref.watch(dioProvider)),
);

/// Comprimir los PDF del ticket y del corte. Las pruebas de widget lo
/// sobrescriben con `false` para leer el texto con `test/helpers/pdf_text.dart`.
final pdfCompressionProvider = Provider<bool>((ref) => true);

/// Detalle de una venta.
final saleDetailProvider = FutureProvider.autoDispose
    .family<SaleDetail, String>(
      (ref, id) => ref.watch(salesApiProvider).get(id),
    );
