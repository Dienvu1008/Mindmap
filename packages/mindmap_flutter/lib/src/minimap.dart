import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'controller.dart';

/// The whole shown map in small, with the part on screen framed. Tap or
/// drag in it to move the view there.
class MindMapMinimap extends StatelessWidget {
  const MindMapMinimap({super.key, required this.controller, this.size = const Size(180, 120)});
  final MindMapController controller;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final layout = controller.layout;
        final b = layout.bounds.inflate(40);
        final scale = math.min(size.width / b.width, size.height / b.height);
        Point2 toMap(Offset local) => Point2(b.left + (local.dx - (size.width - b.width * scale) / 2) / scale,
            b.top + (local.dy - (size.height - b.height * scale) / 2) / scale);
        void go(Offset local) {
          final p = toMap(local);
          final z = controller.view.zoom;
          final vs = controller.viewportSize;
          controller.setViewport(panX: vs.width / 2 - p.x * z, panY: vs.height / 2 - p.y * z);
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
              child: CustomPaint(
                size: size,
                painter: _MinimapPainter(controller.map, layout, b, scale, controller.visibleRect, scheme.primary),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.map, this.layout, this.bounds, this.scale, this.visible, this.frame);
  final MindMap map;
  final MindMapLayout layout;
  final Rect2 bounds;
  final double scale;
  final Rect2 visible;
  final Color frame;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate((size.width - bounds.width * scale) / 2, (size.height - bounds.height * scale) / 2);
    canvas.scale(scale);
    canvas.translate(-bounds.left, -bounds.top);
    for (final b in layout.boxes.values) {
      final color = b.branchIndex == null ? const Color(0xFF455A64) : Color(map.theme.branchColor(b.branchIndex!).value);
      canvas.drawRect(Rect.fromLTWH(b.rect.left, b.rect.top, b.rect.width, b.rect.height), Paint()..color = color.withValues(alpha: 0.8));
    }
    canvas.drawRect(
      Rect.fromLTWH(visible.left, visible.top, visible.width, visible.height),
      Paint()
        ..color = frame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / scale,
    );
  }

  @override
  bool shouldRepaint(_MinimapPainter old) => old.layout != layout || old.visible != visible || old.frame != frame;
}
