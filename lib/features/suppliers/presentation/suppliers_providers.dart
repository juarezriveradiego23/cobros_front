import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/suppliers/data/suppliers_api.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';

final suppliersApiProvider = Provider<SuppliersApi>(
  (ref) => SuppliersApi(ref.watch(dioProvider)),
);

final supplierDetailProvider = FutureProvider.autoDispose
    .family<SupplierDetail, String>(
      (ref, id) => ref.watch(suppliersApiProvider).get(id),
    );
