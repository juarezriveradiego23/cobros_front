import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/auth/domain/auth_failure.dart';
import 'package:cobros_front/features/catalog/domain/money.dart';
import 'package:cobros_front/features/catalog/presentation/catalog_providers.dart';

final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

/// Historial de precios de una variante (más reciente primero).
class PriceHistorySheet extends ConsumerWidget {
  const PriceHistorySheet({
    super.key,
    required this.variantId,
    required this.title,
  });

  final String variantId;
  final String title;

  static Future<void> show(
    BuildContext context, {
    required String variantId,
    required String title,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PriceHistorySheet(variantId: variantId, title: title),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(priceHistoryProvider(variantId));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Historial de precios · $title',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: history.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text(AuthFailure.from(e).message)),
                data: (entries) => entries.isEmpty
                    ? const Center(child: Text('Sin precios registrados'))
                    : ListView.separated(
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final e = entries[index];
                          final until = e.validTo == null
                              ? 'vigente'
                              : 'hasta ${_dateFormat.format(e.validTo!.toLocal())}';
                          return ListTile(
                            title: Text(
                              '${formatMxn(e.price)} · ${e.taxProfile.label}',
                            ),
                            subtitle: Text(
                              [
                                'Base ${formatMxn(e.base)} · '
                                    'IVA ${formatMxn(e.tax)}',
                                '${e.reasonLabel} · desde '
                                    '${_dateFormat.format(e.validFrom.toLocal())}'
                                    ', $until',
                                if (e.createdByUsername != null)
                                  'Por ${e.createdByUsername}',
                              ].join('\n'),
                            ),
                            isThreeLine: true,
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
