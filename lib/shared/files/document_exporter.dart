import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cobros_front/shared/files/document_exporter_io.dart'
    if (dart.library.js_interop) 'package:cobros_front/shared/files/document_exporter_web.dart';

/// Mensajes de exportación (design §16.9).
abstract final class ExportMessages {
  static const String webDownloadedInstead =
      'Tu navegador no permite compartir archivos; se descargó el PDF';
  static const String savedInstead =
      'Este equipo no permite compartir archivos; se guardó el PDF';
  static const String chooseSaveTarget = 'Elige Guardar en Archivos o en Drive';
  static const String saveFailed = 'No se pudo guardar el PDF';
  static const String shareFailed =
      'No se pudo compartir el PDF; usa Descargar PDF';
  static const String printFailed = 'No se pudo imprimir; descarga el PDF';
  static const String whatsappFailed =
      'No se pudo abrir WhatsApp; copia el texto';
  static const String pdfFailed = 'No se pudo generar el PDF';
}

/// Resultado de Compartir.
sealed class ShareOutcome {
  const ShareOutcome();

  const factory ShareOutcome.shared() = ShareShared;
  const factory ShareOutcome.downloadedInstead() = ShareDownloadedInstead;
  const factory ShareOutcome.savedInstead(String path) = ShareSavedInstead;
  const factory ShareOutcome.cancelled() = ShareCancelled;
  const factory ShareOutcome.failed(String message) = ShareFailed;

  /// Lo que se le dice al usuario; `null` si no hace falta mensaje.
  String? get message;
}

class ShareShared extends ShareOutcome {
  const ShareShared();

  @override
  String? get message => null;
}

/// Web sin Web Share de archivos: se descargó con `<a download>`.
class ShareDownloadedInstead extends ShareOutcome {
  const ShareDownloadedInstead();

  @override
  String get message => ExportMessages.webDownloadedInstead;
}

/// Linux o Windows sin compartir archivos: se guardó con el diálogo.
class ShareSavedInstead extends ShareOutcome {
  const ShareSavedInstead(this.path);

  final String path;

  @override
  String get message => ExportMessages.savedInstead;
}

class ShareCancelled extends ShareOutcome {
  const ShareCancelled();

  @override
  String? get message => null;
}

class ShareFailed extends ShareOutcome {
  const ShareFailed(this.message);

  @override
  final String message;
}

/// Resultado de Descargar PDF.
sealed class SaveOutcome {
  const SaveOutcome();

  const factory SaveOutcome.downloaded() = SaveDownloaded;
  const factory SaveOutcome.saved(String path) = SaveSaved;
  const factory SaveOutcome.sharedInstead() = SaveSharedInstead;
  const factory SaveOutcome.cancelled() = SaveCancelled;
  const factory SaveOutcome.failed(String message) = SaveFailed;

  String? get message;
}

/// Web: descarga del navegador.
class SaveDownloaded extends SaveOutcome {
  const SaveDownloaded();

  @override
  String? get message => null;
}

class SaveSaved extends SaveOutcome {
  const SaveSaved(this.path);

  final String path;

  @override
  String get message => 'PDF guardado en $path';
}

/// Android/iOS: se abrió la hoja de compartir para guardarlo.
class SaveSharedInstead extends SaveOutcome {
  const SaveSharedInstead();

  @override
  String get message => ExportMessages.chooseSaveTarget;
}

class SaveCancelled extends SaveOutcome {
  const SaveCancelled();

  @override
  String? get message => null;
}

class SaveFailed extends SaveOutcome {
  const SaveFailed(this.message);

  @override
  final String message;
}

/// Resultado de Imprimir o de abrir una URL.
sealed class ActionOutcome {
  const ActionOutcome();

  const factory ActionOutcome.done() = ActionDone;
  const factory ActionOutcome.cancelled() = ActionCancelled;
  const factory ActionOutcome.failed(String message) = ActionFailed;

  String? get message;
}

class ActionDone extends ActionOutcome {
  const ActionDone();

  @override
  String? get message => null;
}

class ActionCancelled extends ActionOutcome {
  const ActionCancelled();

  @override
  String? get message => null;
}

class ActionFailed extends ActionOutcome {
  const ActionFailed(this.message);

  @override
  final String message;
}

/// Compartir, guardar, imprimir un PDF y abrir una URL según la plataforma
/// (design §16.9). Nunca lanza: toda falla de la plataforma llega como
/// `failed(message)` y se registra con `debugPrint` sin el contenido.
abstract interface class DocumentExporter {
  Future<ShareOutcome> share(Uint8List bytes, String filename);

  Future<SaveOutcome> save(Uint8List bytes, String filename);

  /// Hay impresora disponible (`Printing.info().canPrint`).
  Future<bool> canPrint();

  Future<ActionOutcome> printPdf(Uint8List bytes, String name);

  /// Abre [uri] fuera de la app (WhatsApp con `wa.me`).
  Future<ActionOutcome> openUrl(Uri uri);
}

/// Implementación de la plataforma; las pruebas la sustituyen por
/// `FakeDocumentExporter`.
final documentExporterProvider = Provider<DocumentExporter>(
  (ref) => createDocumentExporter(),
);
