import 'dart:convert';
import 'dart:typed_data';

/// A one-page PDF holding one RGB image, scaled to fit the page.
///
/// Written without a PDF library: a catalog, a page, its content and an
/// image XObject (Flate-compressed RGB). The caller gives the compressor
/// (`zlib.encode` from `dart:io` on native platforms), so this file stays
/// plain Dart.
Uint8List pdfWithImage({
  required int width,
  required int height,
  required Uint8List rgb,
  required List<int> Function(List<int> data) deflate,
  String title = '',
  double maxPageSide = 1190, // A3 long side, in points
}) {
  if (width <= 0 || height <= 0 || rgb.length != width * height * 3) {
    throw ArgumentError('rgb must hold width × height × 3 bytes');
  }
  final scale = maxPageSide / (width > height ? width : height);
  final pw = (width * (scale < 1 ? scale : 1)).toStringAsFixed(2);
  final ph = (height * (scale < 1 ? scale : 1)).toStringAsFixed(2);
  final image = deflate(rgb);
  final content = latin1.encode('q $pw 0 0 $ph 0 0 cm /Im0 Do Q\n');

  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void raw(String s) => out.add(latin1.encode(s));
  void obj(int n, String dict, [List<int>? stream]) {
    offsets.add(out.length);
    raw('$n 0 obj\n$dict\n');
    if (stream != null) {
      raw('stream\n');
      out.add(stream);
      raw('\nendstream\n');
    }
    raw('endobj\n');
  }

  raw('%PDF-1.4\n%\u00e2\u00e3\u00cf\u00d3\n');
  obj(1, '<< /Type /Catalog /Pages 2 0 R >>');
  obj(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  obj(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pw $ph] /Resources << /XObject << /Im0 5 0 R >> >> /Contents 4 0 R >>');
  obj(4, '<< /Length ${content.length} >>', content);
  obj(5, '<< /Type /XObject /Subtype /Image /Width $width /Height $height /ColorSpace /DeviceRGB '
      '/BitsPerComponent 8 /Filter /FlateDecode /Length ${image.length} >>', image);
  obj(6, '<< /Title ${_pdfText(title)} /Producer (mindmap_engine) >>');
  final xref = out.length;
  raw('xref\n0 7\n0000000000 65535 f \n');
  for (final o in offsets) {
    raw('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  raw('trailer\n<< /Size 7 /Root 1 0 R /Info 6 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

/// A PDF text string in UTF-16BE with a byte order mark, as hex, so any
/// title (Vietnamese included) shows in viewers.
String _pdfText(String s) {
  final b = StringBuffer('<FEFF');
  for (final u in s.codeUnits) {
    b.write(u.toRadixString(16).padLeft(4, '0').toUpperCase());
  }
  b.write('>');
  return b.toString();
}
