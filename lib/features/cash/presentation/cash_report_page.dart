import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_models.dart';
import 'package:cobros_front/features/cash/domain/cash_report.dart';
import 'package:cobros_front/features/cash/presentation/cash_providers.dart';
import 'package:cobros_front/features/cash/presentation/widgets/cash_report_actions.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_preview.dart';

/// Corte de una sesión (`/cash/sessions/:id`): preliminar si sigue abierta,
/// definitivo con contado y diferencia si ya se cerró, con Compartir y
/// Descargar PDF. "Volver" regresa a la pantalla anterior o a `/cash`.
class CashReportPage extends ConsumerWidget {
  const CashReportPage({super.key, required this.sessionId});

  final String sessionId;

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/cash');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(cashReportProvider(sessionId));
    final title = switch (report.value) {
      final CashReport r when r.preliminary => 'Corte preliminar',
      _ => 'Corte de caja',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: BackButton(
          key: const Key('report-back'),
          onPressed: () => _back(context),
        ),
      ),
      // Con un corte ya cargado se sigue mostrando mientras se vuelve a
      // pedir: la barra conserva su estado y regenera el PDF si cambia.
      body: switch (report) {
        AsyncValue(:final value?) => _ReportView(report: value),
        AsyncError(:final error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  SalesFailure.from(error).message,
                  key: const Key('report-error'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _back(context),
                      child: const Text('Volver'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          ref.invalidate(cashReportProvider(sessionId)),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});

  final CashReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = report.session;
    final difference = report.difference;
    final counted = report.countedCash;
    final content = buildCashReportContent(report);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${session.cashRegister.name} · ${session.cashier.displayName}',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 24,
          runSpacing: 8,
          children: [
            Text(
              'Esperado ${formatMxn(report.cash.expectedCash)}',
              key: const Key('report-expected'),
              style: theme.textTheme.titleMedium,
            ),
            if (counted != null)
              Text(
                'Contado ${formatMxn(counted)}',
                style: theme.textTheme.titleMedium,
              ),
            if (difference != null)
              Text(
                differenceLabel(difference),
                key: const Key('report-difference'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: difference < Decimal.zero
                      ? theme.colorScheme.error
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        CashReportActions(content: content),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.topLeft,
          child: TicketPreview(content: content),
        ),
      ],
    );
  }
}
