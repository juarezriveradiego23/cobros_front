import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/sale_models.dart';
import 'package:cobros_front/features/sales/domain/sales_failure.dart';
import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/features/sales/presentation/widgets/ticket_preview.dart';

final ticketSettingsProvider = FutureProvider.autoDispose<TicketSettings>(
  (ref) => ref.watch(ticketSettingsApiProvider).get(),
);

/// Renglones del pie que admite la API.
const int ticketFooterMaxLines = 5;

/// Ticket de ejemplo con los datos capturados (encabezado y pie).
TicketContent sampleTicketContent({
  required String tradeName,
  required String? footer,
  required BranchTicketSettings? branch,
}) => TicketContent(
  filename: 'ticket-EJEMPLO.pdf',
  rows: [
    ...ticketHeaderRows(
      TicketInfo(
        tradeName: tradeName,
        branchName: branch?.name ?? 'Sucursal',
        address: branch?.address,
        phone: branch?.phone,
      ),
    ),
    TicketRow.divider,
    const TicketRow('Folio: MATRIZ-000001', bold: true),
    const TicketRow(generalPublicCustomer),
    TicketRow.divider,
    const TicketRow('1 pza Producto de ejemplo'),
    const TicketRow(r'  $10.00 c/u', trailing: r'$10.00'),
    const TicketRow('TOTAL', trailing: r'$10.00', bold: true, size: 12),
    TicketRow.divider,
    if (footer != null)
      for (final line in footer.split('\n'))
        if (line.trim().isNotEmpty)
          TicketRow(line.trim(), align: TicketAlign.center),
    const TicketRow(nonFiscalLegend, align: TicketAlign.center),
  ],
);

/// Datos del ticket (`/settings/ticket`): nombre comercial y pie de la
/// organización, dirección y teléfono por sucursal y vista previa.
class TicketSettingsPage extends ConsumerWidget {
  const TicketSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(ticketSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Datos del ticket')),
      body: switch (settings) {
        AsyncValue(:final value?) => _SettingsForm(settings: value),
        AsyncError(:final error) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(SalesFailure.from(error).message),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => ref.invalidate(ticketSettingsProvider),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _SettingsForm extends ConsumerStatefulWidget {
  const _SettingsForm({required this.settings});

  final TicketSettings settings;

  @override
  ConsumerState<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends ConsumerState<_SettingsForm> {
  late final _tradeName = TextEditingController(
    text: widget.settings.tradeName ?? '',
  );
  late final _footer = TextEditingController(
    text: widget.settings.footer ?? '',
  );
  late final Map<String, TextEditingController> _addresses = {
    for (final b in widget.settings.branches)
      b.id: TextEditingController(text: b.address ?? ''),
  };
  late final Map<String, TextEditingController> _phones = {
    for (final b in widget.settings.branches)
      b.id: TextEditingController(text: b.phone ?? ''),
  };
  late String? _previewBranchId = widget.settings.branches.firstOrNull?.id;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _tradeName.dispose();
    _footer.dispose();
    for (final c in [..._addresses.values, ..._phones.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<TicketSettings> Function() save) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await save();
      messenger.showSnackBar(
        const SnackBar(content: Text('Datos del ticket guardados')),
      );
      ref.invalidate(ticketSettingsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = SalesFailure.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _saveOrganization() => _run(
    () => ref.read(ticketSettingsApiProvider).update({
      'tradeName': _tradeName.text.trim(),
      'footer': _footer.text.trim(),
    }),
  );

  void _saveBranch(String branchId) => _run(
    () => ref.read(ticketSettingsApiProvider).updateBranch(branchId, {
      'address': _addresses[branchId]!.text.trim(),
      'phone': _phones[branchId]!.text.trim(),
    }),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = widget.settings;
    final footerLines = '\n'.allMatches(_footer.text).length + 1;
    final footerError = footerLines > ticketFooterMaxLines
        ? 'El pie admite hasta $ticketFooterMaxLines renglones'
        : null;
    final previewBranch = settings.branches
        .where((b) => b.id == _previewBranchId)
        .firstOrNull;
    final tradeName = _tradeName.text.trim();
    final error = _error;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Organización', style: theme.textTheme.titleMedium),
        TextField(
          key: const Key('ticket-trade-name'),
          controller: _tradeName,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: 'Nombre comercial',
            helperText: 'Vacío: se usa ${settings.effectiveTradeName}',
          ),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('ticket-footer'),
          controller: _footer,
          maxLength: 300,
          minLines: 2,
          maxLines: ticketFooterMaxLines,
          decoration: InputDecoration(
            labelText: 'Pie del ticket',
            errorText: footerError,
          ),
          onChanged: (_) => setState(() {}),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('ticket-save'),
            onPressed: _saving || footerError != null
                ? null
                : _saveOrganization,
            child: const Text('Guardar'),
          ),
        ),
        const Divider(height: 32),
        Text('Sucursales', style: theme.textTheme.titleMedium),
        for (final b in settings.branches)
          Padding(
            key: Key('ticket-branch-${b.id}'),
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(b.name, style: theme.textTheme.titleSmall),
                TextField(
                  key: Key('ticket-branch-${b.id}-address'),
                  controller: _addresses[b.id],
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Dirección'),
                  onChanged: (_) => setState(() {}),
                ),
                TextField(
                  key: Key('ticket-branch-${b.id}-phone'),
                  controller: _phones[b.id],
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono'),
                  onChanged: (_) => setState(() {}),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    key: Key('ticket-branch-${b.id}-save'),
                    onPressed: _saving ? null : () => _saveBranch(b.id),
                    child: const Text('Guardar sucursal'),
                  ),
                ),
              ],
            ),
          ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error,
            key: const Key('ticket-settings-error'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const Divider(height: 32),
        Row(
          children: [
            Expanded(
              child: Text('Vista previa', style: theme.textTheme.titleMedium),
            ),
            if (settings.branches.length > 1)
              DropdownButton<String>(
                value: _previewBranchId,
                items: [
                  for (final b in settings.branches)
                    DropdownMenuItem(value: b.id, child: Text(b.name)),
                ],
                onChanged: (value) => setState(() => _previewBranchId = value),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.topLeft,
          child: TicketPreview(
            content: sampleTicketContent(
              tradeName: tradeName.isEmpty
                  ? settings.effectiveTradeName
                  : tradeName,
              footer: _footer.text.trim().isEmpty ? null : _footer.text,
              branch: previewBranch == null
                  ? null
                  : BranchTicketSettings(
                      id: previewBranch.id,
                      code: previewBranch.code,
                      name: previewBranch.name,
                      address: _blankToNull(_addresses[previewBranch.id]!.text),
                      phone: _blankToNull(_phones[previewBranch.id]!.text),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

String? _blankToNull(String text) => text.trim().isEmpty ? null : text.trim();
