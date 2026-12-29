import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:cobros_front/shared/files/document_exporter.dart';

DocumentExporter createDocumentExporter() => IoDocumentExporter();

const XTypeGroup _pdfGroup = XTypeGroup(
  label: 'PDF',
  extensions: ['pdf'],
  mimeTypes: ['application/pdf'],
  uniformTypeIdentifiers: ['com.adobe.pdf'],
);

/// Android, iOS, macOS, Linux y Windows (design §16.9).
class IoDocumentExporter implements DocumentExporter {
  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  /// `share_plus` no comparte archivos en Linux.
  bool get _canShareFiles => !Platform.isLinux;

  Future<ShareResultStatus> _shareSheet(
    Uint8List bytes,
    String filename,
  ) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, mimeType: 'application/pdf', name: filename),
        ],
        fileNameOverrides: [filename],
      ),
    );
    return result.status;
  }

  @override
  Future<ShareOutcome> share(Uint8List bytes, String filename) async {
    if (_canShareFiles) {
      try {
        final status = await _shareSheet(bytes, filename);
        return status == ShareResultStatus.dismissed
            ? const ShareOutcome.cancelled()
            : const ShareOutcome.shared();
      } on UnimplementedError {
        // Windows anterior a 10 1809: se guarda con el diálogo.
      } catch (e) {
        debugPrint('share: ${e.runtimeType}');
        return const ShareOutcome.failed(ExportMessages.shareFailed);
      }
    }
    return switch (await _saveWithDialog(bytes, filename)) {
      SaveSaved(:final path) => ShareOutcome.savedInstead(path),
      SaveCancelled() => const ShareOutcome.cancelled(),
      _ => const ShareOutcome.failed(ExportMessages.saveFailed),
    };
  }

  @override
  Future<SaveOutcome> save(Uint8List bytes, String filename) async {
    if (!_isMobile) return _saveWithDialog(bytes, filename);
    // Sin diálogo de guardar en Android/iOS: la hoja de compartir ofrece
    // Archivos o Drive.
    try {
      final status = await _shareSheet(bytes, filename);
      return status == ShareResultStatus.dismissed
          ? const SaveOutcome.cancelled()
          : const SaveOutcome.sharedInstead();
    } catch (e) {
      debugPrint('save (share): ${e.runtimeType}');
      return const SaveOutcome.failed(ExportMessages.saveFailed);
    }
  }

  Future<SaveOutcome> _saveWithDialog(Uint8List bytes, String filename) async {
    try {
      final location = await getSaveLocation(
        suggestedName: filename,
        acceptedTypeGroups: const [_pdfGroup],
      );
      if (location == null) return const SaveOutcome.cancelled();
      await File(location.path).writeAsBytes(bytes, flush: true);
      return SaveOutcome.saved(location.path);
    } catch (e) {
      debugPrint('save: ${e.runtimeType}');
      return const SaveOutcome.failed(ExportMessages.saveFailed);
    }
  }

  @override
  Future<bool> canPrint() async {
    try {
      return (await Printing.info()).canPrint;
    } catch (e) {
      debugPrint('canPrint: ${e.runtimeType}');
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
      debugPrint('print: ${e.runtimeType}');
      return const ActionOutcome.failed(ExportMessages.printFailed);
    }
  }

  @override
  Future<ActionOutcome> openUrl(Uri uri) async {
    try {
      final opened = await launchUrl(
        uri,
        mode: _isMobile
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
      return opened
          ? const ActionOutcome.done()
          : const ActionOutcome.failed(ExportMessages.whatsappFailed);
    } catch (e) {
      debugPrint('openUrl: ${e.runtimeType}');
      return const ActionOutcome.failed(ExportMessages.whatsappFailed);
    }
  }
}
