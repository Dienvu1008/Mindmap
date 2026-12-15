import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'controller.dart';

/// The whole shown map in small, with the part on screen framed. Tap or
/// drag in it to move the view there.
///
/// The boxes are drawn once per layout into an image; a frame draws that
/// one image and the frame on top. (Drawing a thousand tiny rectangles on
/// every frame of a pan was most of the GPU time on a phone.)
class MindMapMinimap extends StatefulWidget {
  const MindMapMinimap({super.key, required this.controller, this.size = const Size(180, 120)});
  final MindMapController controller;
  final Size size;

  @override
  State<MindMapMinimap> createState() => _MindMapMinimapState();
}

class _MindMapMinimapState extends State<MindMapMinimap> {
  ui.Image? _image;
  Object? _imageKey;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  /// The boxes as an image, made again only when what it shows changed.
  ui.Image _boxes(MindMapLayout layout, MindMapTheme theme, Rect2 b, double scale, double dpr) {
    final key = (layout, theme, widget.size, dpr);
    if (_image != null && _imageKey == key) return _image!;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(dpr);
    _toMapSpace(canvas, widget.size, b, scale);
    final paint = Paint();
    for (final box in layout.boxes.values) {
      final color = box.branchIndex == null ? const Color(0xFF455A64) : Color(theme.branchColor(box.branchIndex!).value);
      paint.color = color.withValues(alpha: 0.8);
      canvas.drawRect(Rect.fromLTWH(box.rect.left, box.rect.top, box.rect.width, box.rect.height), paint);
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync((widget.size.width * dpr).ceil(), (widget.size.height * dpr).ceil());
    pic.dispose();
    _image?.dispose();
    _image = img;
    _imageKey = key;
    return img;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final size = widget.size;
    final scheme = Theme.of(context).colorScheme;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final layout = c.layout;
        final b = layout.bounds.inflate(40);
        final scale = math.min(size.width / b.width, size.height / b.height);
        final image = _boxes(layout, c.map.theme, b, scale, dpr);
        Point2 toMap(Offset local) => Point2(b.left + (local.dx - (size.width - b.width * scale) / 2) / scale,
            b.top + (local.dy - (size.height - b.height * scale) / 2) / scale);
        void go(Offset local) {
          final p = toMap(local);
          final z = c.view.zoom;
          final vs = c.viewportSize;
          c.setViewport(panX: vs.width / 2 - p.x * z, panY: vs.height / 2 - p.y * z);
        }

        return Semantics(
          label: 'Mini-map',
          child: Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(8),
            color: scheme.surface.withValues(alpha: 0.92),
            clipBehavior: Clip.antiAlias,
            child: GestureDetector(
              onTapDown: (d) => go(d.localPosition),
              onPanUpdate: (d) => go(d.localPosition),
              child: SizedBox.fromSize(
                size: size,
                child: ListenableBuilder(
                  listenable: c.viewportListenable,
                  builder: (context, _) => CustomPaint(
                    painter: _MinimapPainter(image, dpr, b, scale, c.visibleRect, scheme.primary),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

void _toMapSpace(Canvas canvas, Size size, Rect2 bounds, double scale) {
  canvas.translate((size.width - bounds.width * scale) / 2, (size.height - bounds.height * scale) / 2);
  canvas.scale(scale);
  canvas.translate(-bounds.left, -bounds.top);
}

class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.image, this.dpr, this.bounds, this.scale, this.visible, this.frame);
  final ui.Image image;
  final double dpr;
  final Rect2 bounds;
  final double scale;
  final Rect2 visible;
  final Color frame;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
    _toMapSpace(canvas, size, bounds, scale);
    canvas.drawRect(
      Rect.fromLTWH(visible.left, visible.top, visible.width, visible.height),
      Paint()
        ..color = frame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / scale,
    );
  }

  @override
  bool shouldRepaint(_MinimapPainter old) => old.image != image || old.visible != visible || old.frame != frame;
}
