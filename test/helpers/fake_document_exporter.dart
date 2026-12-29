import 'dart:typed_data';

import 'package:cobros_front/shared/files/document_exporter.dart';

/// [DocumentExporter] de pruebas: registra cada llamada y devuelve los
/// resultados configurados.
class FakeDocumentExporter implements DocumentExporter {
  FakeDocumentExporter({
    this.shareOutcome = const ShareOutcome.shared(),
    this.saveOutcome = const SaveOutcome.saved('/tmp/ticket.pdf'),
    this.printOutcome = const ActionOutcome.done(),
    this.openUrlOutcome = const ActionOutcome.done(),
    this.printAvailable = true,
  });

  ShareOutcome shareOutcome;
  SaveOutcome saveOutcome;
  ActionOutcome printOutcome;
  ActionOutcome openUrlOutcome;
  bool printAvailable;

  final List<({Uint8List bytes, String filename})> shared = [];
  final List<({Uint8List bytes, String filename})> saved = [];
  final List<({Uint8List bytes, String name})> printed = [];
  final List<Uri> openedUrls = [];

  @override
  Future<ShareOutcome> share(Uint8List bytes, String filename) async {
    shared.add((bytes: bytes, filename: filename));
    return shareOutcome;
  }

  @override
  Future<SaveOutcome> save(Uint8List bytes, String filename) async {
    saved.add((bytes: bytes, filename: filename));
    return saveOutcome;
  }

  @override
  Future<bool> canPrint() async => printAvailable;

  @override
  Future<ActionOutcome> printPdf(Uint8List bytes, String name) async {
    printed.add((bytes: bytes, name: name));
    return printOutcome;
  }

  @override
  Future<ActionOutcome> openUrl(Uri uri) async {
    openedUrls.add(uri);
    return openUrlOutcome;
  }
}
