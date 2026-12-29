import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

/// DejaVu Sans Mono Regular y Bold de `assets/fonts/` para el ticket y el
/// corte en PDF (design §16.8).
class TicketFonts {
  const TicketFonts({required this.regular, required this.bold});

  static const String regularAsset = 'assets/fonts/DejaVuSansMono.ttf';
  static const String boldAsset = 'assets/fonts/DejaVuSansMono-Bold.ttf';

  final pw.Font regular;
  final pw.Font bold;

  static TicketFonts? _cache;

  /// Lee los TTF con `rootBundle` (también en `flutter test`) y guarda las
  /// fuentes ya cargadas (no el `Future`, que queda ligado a la zona que lo
  /// creó). Si falla, la siguiente llamada lo vuelve a intentar.
  static Future<TicketFonts> load() async => _cache ??= await _load();

  static Future<TicketFonts> _load() async {
    final regular = await rootBundle.load(regularAsset);
    final bold = await rootBundle.load(boldAsset);
    return TicketFonts(regular: pw.Font.ttf(regular), bold: pw.Font.ttf(bold));
  }
}
