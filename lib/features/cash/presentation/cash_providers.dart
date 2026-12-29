import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/cash/data/cash_api.dart';

final cashApiProvider = Provider<CashApi>(
  (ref) => CashApi(ref.watch(dioProvider)),
);
