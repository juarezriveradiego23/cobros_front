import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/pos/data/pos_api.dart';

final posApiProvider = Provider<PosApi>(
  (ref) => PosApi(ref.watch(dioProvider)),
);
