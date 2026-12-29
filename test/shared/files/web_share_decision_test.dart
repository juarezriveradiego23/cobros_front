import 'package:flutter_test/flutter_test.dart';

import 'package:cobros_front/shared/files/document_exporter.dart';
import 'package:cobros_front/shared/files/web_share_decision.dart';

/// Las cinco filas de "Compartir en web" (design §16.9).
void main() {
  test('sin Web Share de archivos → se descarga con mensaje', () {
    final decision = webShareDecision(canShareFiles: false);
    expect(decision, WebShareDecision.download);
    final outcome = decision.toOutcome();
    expect(outcome, isA<ShareDownloadedInstead>());
    expect(
      outcome.message,
      'Tu navegador no permite compartir archivos; se descargó el PDF',
    );
  });

  test('la promesa se resolvió → compartido, sin mensaje', () {
    final decision = webShareDecision(canShareFiles: true);
    expect(decision, WebShareDecision.shared);
    expect(decision.toOutcome(), isA<ShareShared>());
    expect(decision.toOutcome().message, isNull);
  });

  test('AbortError → cancelado, sin mensaje', () {
    final decision = webShareDecision(
      canShareFiles: true,
      errorName: 'AbortError',
    );
    expect(decision, WebShareDecision.cancelled);
    expect(decision.toOutcome(), isA<ShareCancelled>());
    expect(decision.toOutcome().message, isNull);
  });

  test('NotAllowedError → se descarga con el mismo mensaje', () {
    final decision = webShareDecision(
      canShareFiles: true,
      errorName: 'NotAllowedError',
    );
    expect(decision, WebShareDecision.download);
    expect(decision.toOutcome(), isA<ShareDownloadedInstead>());
    expect(
      decision.toOutcome().message,
      'Tu navegador no permite compartir archivos; se descargó el PDF',
    );
  });

  test('otro error → falla con "usa Descargar PDF"', () {
    for (final name in ['DataError', 'TypeError', 'unknown']) {
      final decision = webShareDecision(canShareFiles: true, errorName: name);
      expect(decision, WebShareDecision.failed, reason: name);
      final outcome = decision.toOutcome();
      expect(outcome, isA<ShareFailed>());
      expect(outcome.message, 'No se pudo compartir el PDF; usa Descargar PDF');
    }
  });
}
