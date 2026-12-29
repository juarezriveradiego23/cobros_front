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

  static Future<TicketFonts>? _cache;

  /// Lee los TTF con `rootBundle` (también en `flutter test`) una sola vez.
  /// Si falla, la siguiente llamada lo vuelve a intentar.
  static Future<TicketFonts> load() =>
      _cache ??= _load().catchError((Object e) {
        _cache = null;
        throw e;
      });

  static Future<TicketFonts> _load() async {
    final regular = await rootBundle.load(regularAsset);
    final bold = await rootBundle.load(boldAsset);
    return TicketFonts(regular: pw.Font.ttf(regular), bold: pw.Font.ttf(bold));
  }
}
