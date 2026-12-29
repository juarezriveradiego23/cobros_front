import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

import 'package:cobros_front/shared/files/document_exporter.dart';
import 'package:cobros_front/shared/files/web_share_decision.dart';

DocumentExporter createDocumentExporter() => WebDocumentExporter();

/// Web: Web Share API directa con `package:web` (no `share_plus`, que no
/// distingue compartir de descargar) y descarga con `<a download>`
/// (design §16.9).
class WebDocumentExporter implements DocumentExporter {
  @override
  Future<ShareOutcome> share(Uint8List bytes, String filename) async {
    try {
      final file = web.File(
        [bytes.toJS].toJS,
        filename,
        web.FilePropertyBag(type: 'application/pdf'),
      );
      final data = web.ShareData(files: [file].toJS);
      bool canShareFiles;
      try {
        // Firefox de escritorio no tiene el método: lanza.
        canShareFiles = web.window.navigator.canShare(data);
      } catch (_) {
        canShareFiles = false;
      }
      if (!canShareFiles) {
        _downloadWithAnchor(bytes, filename);
        return const ShareOutcome.downloadedInstead();
      }
      String? errorName;
      try {
        await web.window.navigator.share(data).toDart;
      } catch (e) {
        errorName = _domErrorName(e) ?? 'unknown';
        debugPrint('share web: $errorName');
      }
      final decision = webShareDecision(
        canShareFiles: true,
        errorName: errorName,
      );
      if (decision == WebShareDecision.download) {
        _downloadWithAnchor(bytes, filename);
      }
      return decision.toOutcome();
    } catch (e) {
      debugPrint('share web: ${e.runtimeType}');
      return const ShareOutcome.failed(ExportMessages.shareFailed);
    }
  }

  /// La promesa rechazada llega como un `JSObject` (`DOMException`); se lee
  /// su `name` sin una prueba de tipo, que no es fiable en dart2js/dart2wasm.
  static String? _domErrorName(Object error) {
    try {
      return (error as JSObject).getProperty<JSString?>('name'.toJS)?.toDart;
    } catch (_) {
      return null;
    }
  }

  static void _downloadWithAnchor(Uint8List bytes, String filename) {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/pdf'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = filename
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }

  @override
  Future<SaveOutcome> save(Uint8List bytes, String filename) async {
    try {
      _downloadWithAnchor(bytes, filename);
      return const SaveOutcome.downloaded();
    } catch (e) {
      debugPrint('save web: ${e.runtimeType}');
      return const SaveOutcome.failed(ExportMessages.saveFailed);
    }
  }

  @override
  Future<bool> canPrint() async {
    try {
      return (await Printing.info()).canPrint;
    } catch (e) {
      debugPrint('canPrint web: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<ActionOutcome> printPdf(Uint8List bytes, String name) async {
    try {
      final done = await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: name,
      );
      return done
          ? const ActionOutcome.done()
          : const ActionOutcome.cancelled();
    } catch (e) {
      debugPrint('print web: ${e.runtimeType}');
      return const ActionOutcome.failed(ExportMessages.printFailed);
    }
  }

  @override
  Future<ActionOutcome> openUrl(Uri uri) async {
    try {
      final opened = await launchUrl(uri, webOnlyWindowName: '_blank');
      return opened
          ? const ActionOutcome.done()
          : const ActionOutcome.failed(ExportMessages.whatsappFailed);
    } catch (e) {
      debugPrint('openUrl web: ${e.runtimeType}');
      return const ActionOutcome.failed(ExportMessages.whatsappFailed);
    }
  }
}
