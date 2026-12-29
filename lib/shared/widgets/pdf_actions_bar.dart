import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/sales/domain/ticket_content.dart';
import 'package:cobros_front/features/sales/domain/ticket_pdf.dart';
import 'package:cobros_front/features/sales/presentation/sales_providers.dart';
import 'package:cobros_front/features/sales/presentation/ticket_fonts.dart';
import 'package:cobros_front/shared/files/document_exporter.dart';

/// Genera el PDF de un documento de rollo; las pruebas lo sustituyen para
/// simular una falla.
typedef RollPdfBuilder =
    Future<Uint8List> Function(
      TicketContent content, {
      required bool compress,
    });

final rollPdfBuilderProvider = Provider<RollPdfBuilder>(
  (ref) =>
      (content, {required compress}) async => buildRollPdf(
        content,
        await TicketFonts.load(),
        compress: compress,
        title: content.filename,
      ),
);

/// Compartir, Descargar PDF e Imprimir (si hay impresora y [allowPrint]) de un
/// documento de rollo de 80 mm (ticket o corte, design §16.9). Los bytes se
/// generan al montarse y otra vez solo si cambia [content] (así Compartir no
/// espera y conserva la activación del usuario); mientras tanto los botones
/// de PDF muestran un indicador y están deshabilitados. Una generación que
/// termina tarde se descarta. Las fallas se avisan con un `SnackBar` y la
/// pantalla sigue abierta. [extraActions] va al final (WhatsApp del ticket).
class PdfActionsBar extends ConsumerStatefulWidget {
  const PdfActionsBar({
    super.key,
    required this.content,
    required this.keyPrefix,
    this.allowPrint = true,
    this.extraActions = const [],
  });

  final TicketContent content;

  /// Prefijo de las claves de los botones (`<prefijo>-share`, `-save`,
  /// `-print`).
  final String keyPrefix;
  final bool allowPrint;
  final List<Widget> extraActions;

  @override
  ConsumerState<PdfActionsBar> createState() => _PdfActionsBarState();
}

class _PdfActionsBarState extends ConsumerState<PdfActionsBar> {
  Uint8List? _bytes;
  bool _generating = false;
  bool _canPrint = false;

  /// Sube con cada generación; un resultado de otra generación se descarta.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _generate();
    if (widget.allowPrint) _checkPrinter();
  }

  @override
  void didUpdateWidget(PdfActionsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.content != oldWidget.content) _generate();
  }

  Future<void> _checkPrinter() async {
    final exporter = ref.read(documentExporterProvider);
    bool available;
    try {
      available = await exporter.canPrint();
    } catch (e) {
      debugPrint('canPrint: $e');
      available = false;
    }
    if (mounted) setState(() => _canPrint = available);
  }

  /// Desde `initState` y `didUpdateWidget` (sin `setState`: después viene
  /// `build`) o desde un botón.
  Future<void> _generate() async {
    final generation = ++_generation;
    final content = widget.content;
    final compress = ref.read(pdfCompressionProvider);
    final build = ref.read(rollPdfBuilderProvider);
    _bytes = null;
    _generating = true;
    try {
      final bytes = await build(content, compress: compress);
      if (!mounted || generation != _generation) return;
      setState(() {
        _bytes = bytes;
        _generating = false;
      });
    } catch (e) {
      debugPrint('PDF: no se pudo generar (${e.runtimeType})');
      if (!mounted || generation != _generation) return;
      setState(() => _generating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(ExportMessages.pdfFailed),
          action: SnackBarAction(label: 'Reintentar', onPressed: _regenerate),
        ),
      );
    }
  }

  /// Vuelve a generar desde un botón (con el indicador de progreso).
  void _regenerate() {
    if (!mounted) return;
    _generate();
    setState(() {});
  }

  void _show(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Con los bytes listos corre [action]; si la generación falló, la repite.
  Future<void> _withBytes(
    Future<String?> Function(Uint8List bytes) action,
  ) async {
    final bytes = _bytes;
    if (bytes == null) return _regenerate();
    _show(await action(bytes));
  }

  @override
  Widget build(BuildContext context) {
    final exporter = ref.watch(documentExporterProvider);
    final filename = widget.content.filename;
    final prefix = widget.keyPrefix;
    final busy = _generating;
    Widget icon(IconData data) => busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(data);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          key: Key('$prefix-share'),
          onPressed: busy
              ? null
              : () => _withBytes(
                  (b) async => (await exporter.share(b, filename)).message,
                ),
          icon: icon(Icons.share_outlined),
          label: const Text('Compartir'),
        ),
        OutlinedButton.icon(
          key: Key('$prefix-save'),
          onPressed: busy
              ? null
              : () => _withBytes(
                  (b) async => (await exporter.save(b, filename)).message,
                ),
          icon: icon(Icons.download_outlined),
          label: const Text('Descargar PDF'),
        ),
        if (widget.allowPrint && _canPrint)
          OutlinedButton.icon(
            key: Key('$prefix-print'),
            onPressed: busy
                ? null
                : () => _withBytes(
                    (b) async => (await exporter.printPdf(b, filename)).message,
                  ),
            icon: icon(Icons.print_outlined),
            label: const Text('Imprimir'),
          ),
        ...widget.extraActions,
      ],
    );
  }
}
