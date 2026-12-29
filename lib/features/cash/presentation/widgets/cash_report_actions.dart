import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/cash/domain/cash_report.dart';
import 'package:cobros_front/shared/widgets/pdf_actions_bar.dart';

/// Compartir y Descargar PDF del corte (design §16.9). Vuelve a generar el
/// PDF cuando cambia [content] (por ejemplo, al invalidar el corte).
class CashReportActions extends StatelessWidget {
  const CashReportActions({super.key, required this.content});

  final CashReportContent content;

  @override
  Widget build(BuildContext context) =>
      PdfActionsBar(content: content, keyPrefix: 'report', allowPrint: false);
}
