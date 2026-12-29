import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/core/network/dio_provider.dart';
import 'package:cobros_front/features/auth/presentation/auth_providers.dart';
import 'package:cobros_front/features/cash/data/cash_api.dart';
import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/domain/cash_report.dart';

final cashApiProvider = Provider<CashApi>(
  (ref) => CashApi(ref.watch(dioProvider)),
);

/// Sesión de caja abierta del usuario; `null` si no tiene (404
/// `cash_session_not_found`).
final currentCashSessionProvider = FutureProvider.autoDispose<CashSessionView?>(
  (ref) => ref.watch(cashApiProvider).current(),
);

/// Último corte propio ("Último corte" de `CashPage`): la sesión cerrada más
/// reciente del usuario, o `null`.
final lastClosedSessionProvider = FutureProvider.autoDispose<CashSessionView?>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final page = await ref
      .watch(cashApiProvider)
      .sessions(
        status: CashSessionStatus.closed,
        cashierId: user.id,
        page: 1,
        pageSize: 1,
      );
  return page.items.isEmpty ? null : page.items.first;
});

/// Cajas activas (abrir caja y filtros).
final activeCashRegistersProvider =
    FutureProvider.autoDispose<List<CashRegisterView>>(
      (ref) => ref.watch(cashApiProvider).registers(),
    );

/// Corte de una sesión (preliminar si sigue abierta).
final cashReportProvider = FutureProvider.autoDispose
    .family<CashReport, String>(
      (ref, sessionId) => ref.watch(cashApiProvider).report(sessionId),
    );

/// Errores de caja que significan que la sesión del formulario ya no es la
/// vigente: cierran el formulario, se avisan en un `SnackBar` y refrescan
/// [currentCashSessionProvider] (design §16.6, R4).
const Set<String> cashSessionGoneCodes = {
  'cash_session_closed',
  'cash_session_not_owner',
  'cash_session_already_open',
};

/// Errores del POS que significan que ya no hay sesión abierta (R3): se
/// refresca [currentCashSessionProvider].
const Set<String> posSessionLostCodes = {
  'cash_session_required',
  'cash_session_closed',
};
