import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

void main() {
  test('a one-page PDF with the image, a correct cross-reference table and a Unicode title', () {
    final rgb = Uint8List(4 * 3 * 3)..fillRange(0, 36, 200);
    final pdf = pdfWithImage(width: 4, height: 3, rgb: rgb, deflate: zlib.encode, title: 'Bản đồ (1)');
    final text = latin1.decode(pdf);
    expect(text, startsWith('%PDF-1.4'));
    expect(text, endsWith('%%EOF\n'));
    expect(text, contains('/Width 4 /Height 3'));
    // Every xref offset points at its object.
    final xrefAt = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)![1]!);
    final rows = text.substring(xrefAt).split('\n').skip(3).take(6).toList();
    for (var i = 0; i < rows.length; i++) {
      final off = int.parse(rows[i].substring(0, 10));
      expect(text.substring(off), startsWith('${i + 1} 0 obj'));
    }
    // The image stream inflates back to the pixels.
    final start = text.indexOf('stream\n', text.indexOf('/Subtype /Image')) + 7;
    final len = int.parse(RegExp(r'/Subtype /Image[^>]*/Length (\d+)').firstMatch(text)![1]!);
    expect(zlib.decode(pdf.sublist(start, start + len)), rgb);
    expect(text, contains('<FEFF0042'));
  });

  test('a buffer of the wrong size is refused', () {
    expect(() => pdfWithImage(width: 2, height: 2, rgb: Uint8List(5), deflate: zlib.encode), throwsArgumentError);
  });
}
