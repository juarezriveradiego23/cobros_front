/// Decisión pura del resultado de compartir en web (design §16.9). No
/// importa `package:web`, así que se prueba en la VM.
library;

import 'package:cobros_front/shared/files/document_exporter.dart';

enum WebShareDecision {
  shared,
  cancelled,
  download,
  failed;

  ShareOutcome toOutcome() => switch (this) {
    WebShareDecision.shared => const ShareOutcome.shared(),
    WebShareDecision.cancelled => const ShareOutcome.cancelled(),
    WebShareDecision.download => const ShareOutcome.downloadedInstead(),
    WebShareDecision.failed => const ShareOutcome.failed(
      ExportMessages.shareFailed,
    ),
  };
}

/// [canShareFiles]: `navigator.canShare({ files })`. [errorName]: nombre del
/// `DOMException` con el que se rechazó `navigator.share()`; `null` si se
/// resolvió.
WebShareDecision webShareDecision({
  required bool canShareFiles,
  String? errorName,
}) {
  if (!canShareFiles) return WebShareDecision.download;
  return switch (errorName) {
    null => WebShareDecision.shared,
    'AbortError' => WebShareDecision.cancelled,
    // Se perdió la activación del usuario o lo prohíbe la política del sitio.
    'NotAllowedError' => WebShareDecision.download,
    _ => WebShareDecision.failed,
  };
}
