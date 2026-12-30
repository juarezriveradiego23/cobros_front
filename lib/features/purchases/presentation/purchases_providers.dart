import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/purchases/data/purchases_api.dart';
import 'package:cobros_front/features/purchases/domain/purchase_models.dart';
import 'package:cobros_front/features/purchases/domain/purchase_order_pdf.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';

final purchasesApiProvider = Provider<PurchasesApi>(
  (ref) => PurchasesApi(ref.watch(dioProvider)),
);

final purchaseOrderDetailProvider = FutureProvider.autoDispose
    .family<PurchaseOrderDetail, String>(
      (ref, id) => ref.watch(purchasesApiProvider).get(id),
    );

/// Genera el PDF de la orden de compra; las pruebas lo sustituyen.
typedef PurchaseOrderPdfBuilder = Future<Uint8List> Function(
  PurchaseOrderPdfContent content, {
  required bool compress,
});

final purchaseOrderPdfBuilderProvider = Provider<PurchaseOrderPdfBuilder>(
  (ref) =>
      (content, {required compress}) async => buildPurchaseOrderPdf(
        content,
        await TicketFonts.load(),
        compress: compress,
      ),
);
