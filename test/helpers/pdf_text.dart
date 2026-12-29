import 'dart:convert';
import 'dart:typed_data';

/// Texto de un PDF de `package:pdf` 3.14.0 generado con `compress: false`.
///
/// Las fuentes TTF van como Type0: cada `[<hex>]TJ` trae CID de 2 bytes (4
/// dígitos hexadecimales) que se traducen con el ToUnicode CMap
/// (`beginbfchar`) de la fuente activa (`/F<n> <size> Tf`, donde `<n>` es el
/// número del objeto de la fuente). `package:pdf` dibuja cada palabra por
/// separado: las palabras con la misma línea base (con las traslaciones `cm`
/// aplicadas) se unen con un espacio y cada línea va en su renglón.
///
/// Si no encuentra ningún `TJ` lanza [StateError], para que una prueba no
/// pase con un texto vacío (PDF comprimido o formato distinto).
String pdfText(Uint8List bytes) {
  final pdf = latin1.decode(bytes);
  final objects = <int, String>{
    for (final m in RegExp(
      r'(\d+) 0 obj(.*?)endobj',
      dotAll: true,
    ).allMatches(pdf))
      int.parse(m.group(1)!): m.group(2)!,
  };
  final cmaps = <int, Map<int, String>>{};
  for (final entry in objects.entries) {
    final toUnicode = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(entry.value);
    if (toUnicode == null) continue;
    final cmap = objects[int.parse(toUnicode.group(1)!)] ?? '';
    cmaps[entry.key] = {
      for (final m in RegExp(
        r'<([0-9A-Fa-f]{4})> <([0-9A-Fa-f]+)>',
      ).allMatches(cmap))
        int.parse(m.group(1)!, radix: 16): _utf16(m.group(2)!),
    };
  }

  final token = RegExp(
    r'(?<q>\bq\b)|(?<Q>\bQ\b)'
    r'|(?<cm>(?:[-\d.]+ ){4}(?<tx>[-\d.]+) (?<ty>[-\d.]+) cm)'
    r'|/F(?<font>\d+) [\d.]+ Tf'
    r'|(?<tdx>[-\d.]+) (?<tdy>[-\d.]+) Td'
    r'|\[<(?<hex>[0-9a-fA-F]*)>\]TJ',
  );
  // Solo los flujos de contenido de las páginas (los TTF van sin comprimir y
  // podrían parecer operadores).
  final contents = [
    for (final m in RegExp(r'/Contents (\d+) 0 R').allMatches(pdf))
      objects[int.parse(m.group(1)!)] ?? '',
  ].join('\n');
  final lines = <String>[];
  final stack = <double>[];
  var offsetY = 0.0;
  var font = -1;
  var y = 0.0;
  double? lastY;
  var found = false;
  for (final m in token.allMatches(contents)) {
    if (m.namedGroup('q') != null) {
      stack.add(offsetY);
    } else if (m.namedGroup('Q') != null) {
      if (stack.isNotEmpty) offsetY = stack.removeLast();
    } else if (m.namedGroup('cm') != null) {
      offsetY += double.parse(m.namedGroup('ty')!);
    } else if (m.namedGroup('font') != null) {
      font = int.parse(m.namedGroup('font')!);
    } else if (m.namedGroup('tdy') != null) {
      y = offsetY + double.parse(m.namedGroup('tdy')!);
    } else if (m.namedGroup('hex') != null) {
      found = true;
      final cmap = cmaps[font] ?? const {};
      final hex = m.namedGroup('hex')!;
      final word = StringBuffer();
      for (var i = 0; i + 4 <= hex.length; i += 4) {
        word.write(cmap[int.parse(hex.substring(i, i + 4), radix: 16)] ?? '');
      }
      if (lastY != null && (lastY - y).abs() < 0.5) {
        lines[lines.length - 1] = '${lines.last} $word';
      } else {
        lines.add(word.toString());
      }
      lastY = y;
    }
  }
  if (!found) {
    throw StateError(
      'pdfText: el PDF no tiene operadores [<hex>]TJ; ¿se generó con '
      'compress: false?',
    );
  }
  return lines.join('\n');
}

String _utf16(String hex) => String.fromCharCodes([
  for (var i = 0; i + 4 <= hex.length; i += 4)
    int.parse(hex.substring(i, i + 4), radix: 16),
]);

/// Ancho de la primera página en puntos (`/MediaBox`).
double pdfPageWidth(Uint8List bytes) {
  final box = RegExp(
    r'/MediaBox\s*\[\s*([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s*\]',
  ).firstMatch(latin1.decode(bytes));
  if (box == null) throw StateError('pdfPageWidth: sin /MediaBox');
  return double.parse(box.group(3)!) - double.parse(box.group(1)!);
}
