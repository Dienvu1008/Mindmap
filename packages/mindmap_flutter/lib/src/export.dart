import 'dart:io' show zlib;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'controller.dart';
import 'painter.dart';
import 'view_theme.dart';

/// Images and documents of what a controller shows (folded branches stay
/// folded, a focused branch is exported alone). The host saves the bytes.
class MindMapExport {
  const MindMapExport._();

  /// The image as [ui.Image]: the shown map at [pixelRatio], the longest
  /// side at most [maxSide] pixels (the ratio is lowered to fit).
  static Future<ui.Image> image(MindMapController c, {double pixelRatio = 2, int maxSide = 8192, double padding = 32, MindMapViewTheme viewTheme = const MindMapViewTheme()}) async {
    final layout = c.layout;
    final b = layout.bounds.inflate(padding);
    final ratio = math.min(pixelRatio, maxSide / math.max(b.width, b.height));
    final w = math.max(1, (b.width * ratio).ceil()), h = math.max(1, (b.height * ratio).ceil());
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(ratio);
    canvas.drawRect(Rect.fromLTWH(0, 0, b.width, b.height), Paint()..color = Color(c.map.theme.background.value));
    canvas.translate(-b.left, -b.top);
    MindMapPainter(
      map: c.map,
      layout: layout,
      sizer: c.sizer,
      zoom: 1,
      pan: Offset.zero,
      viewTheme: viewTheme,
      paintBackground: false,
      cull: false,
    ).paintMap(canvas, b);
    final pic = rec.endRecording();
    try {
      return await pic.toImage(w, h);
    } finally {
      pic.dispose();
    }
  }

  /// PNG bytes (see [image]).
  static Future<Uint8List> png(MindMapController c, {double pixelRatio = 2, int maxSide = 8192}) async {
    final img = await image(c, pixelRatio: pixelRatio, maxSide: maxSide);
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }

  /// A one-page PDF holding the image (text is part of the picture, so any
  /// script prints exactly as on screen). Native platforms only (zlib).
  static Future<Uint8List> pdf(MindMapController c, {double pixelRatio = 2, int maxSide = 6000}) async {
    final img = await image(c, pixelRatio: pixelRatio, maxSide: maxSide);
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final rgba = data!.buffer.asUint8List();
      final rgb = Uint8List(img.width * img.height * 3);
      for (var i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
        // The background is opaque, so alpha is 255 everywhere it matters.
        rgb[j] = rgba[i];
        rgb[j + 1] = rgba[i + 1];
        rgb[j + 2] = rgba[i + 2];
      }
      return pdfWithImage(width: img.width, height: img.height, rgb: rgb, deflate: zlib.encode, title: c.map.title);
    } finally {
      img.dispose();
    }
  }

  /// SVG text, with each node's lines broken as on screen.
  static ExportResult<String> svg(MindMapController c, {String? fontFamily}) {
    final layout = c.layout;
    final lines = {
      for (final b in layout.boxes.values) b.id: c.sizer.linesOf(c.map.node(b.id)!, c.map.depthOf(b.id) ?? 0),
    };
    final exporter = SvgExporter(
      baseFontSize: c.sizer.baseStyle.fontSize ?? 14,
      fontFamily: fontFamily ?? c.sizer.baseStyle.fontFamily ?? 'Inter, Noto Sans, Segoe UI, Roboto, sans-serif',
    );
    return exporter.export(c.map, layout, lines: lines);
  }
}
