import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'text_sizer.dart';
import 'view_theme.dart';

/// Where a dragged node would land.
enum DropPlace { before, inside, after }

@immutable
class DropTarget {
  const DropTarget(this.nodeId, this.place);
  final String nodeId;
  final DropPlace place;
  @override
  bool operator ==(Object other) => other is DropTarget && other.nodeId == nodeId && other.place == place;
  @override
  int get hashCode => Object.hash(nodeId, place);
}

/// Transient drawing state of a gesture (a drag, a link being drawn).
@immutable
class CanvasOverlay {
  const CanvasOverlay({this.dragIds = const [], this.dragAt, this.drop, this.linkFrom, this.linkTo});
  final List<String> dragIds;
  final Point2? dragAt;
  final DropTarget? drop;
  final String? linkFrom;
  final Point2? linkTo;
  static const none = CanvasOverlay();
}

Color _c(ArgbColor a) => Color(a.value);

/// Paints a laid-out map in map coordinates. [transform] maps them to the
/// screen; only what is inside [visible] (map coordinates) is drawn.
class MindMapPainter extends CustomPainter {
  MindMapPainter({
    required this.map,
    required this.layout,
    required this.sizer,
    required this.zoom,
    required this.pan,
    required this.viewTheme,
    this.selected = const {},
    this.highlighted = const {},
    this.editingId,
    this.overlay = CanvasOverlay.none,
    this.paintBackground = true,
    this.cull = true,
  });

  final MindMap map;
  final MindMapLayout layout;
  final FlutterNodeSizer sizer;
  final double zoom;
  final Offset pan;
  final MindMapViewTheme viewTheme;
  final Set<String> selected;
  final Set<String> highlighted;
  final String? editingId;
  final CanvasOverlay overlay;
  final bool paintBackground;
  final bool cull;

  @override
  void paint(Canvas canvas, Size size) {
    if (paintBackground) canvas.drawRect(Offset.zero & size, Paint()..color = _c(map.theme.background));
    canvas.save();
    canvas.translate(pan.dx, pan.dy);
    canvas.scale(zoom);
    final visible = cull
        ? Rect2.fromLTRB(-pan.dx / zoom, -pan.dy / zoom, (size.width - pan.dx) / zoom, (size.height - pan.dy) / zoom).inflate(40)
        : layout.bounds.inflate(40);
    paintMap(canvas, visible);
    canvas.restore();
  }

  /// Draws into [canvas] already in map coordinates (also used by the
  /// image export).
  void paintMap(Canvas canvas, Rect2 visible) {
    final lineWidth = map.theme.lineWidth.toDouble();
    final dragged = <String>{for (final id in overlay.dragIds) ...map.subtreeIds(id)};
    final base = map.depthOf(layout.rootId) ?? 0;

    // Parent-child lines.
    for (final c in layout.connectors) {
      final lo = Rect2.fromLTRB(math.min(c.from.x, c.to.x), math.min(c.from.y, c.to.y), math.max(c.from.x, c.to.x), math.max(c.from.y, c.to.y));
      if (!lo.inflate(2).overlaps(visible) && !visible.contains(c.from)) continue;
      final box = layout.boxes[c.childId]!;
      final st = resolveNodeStyle(map, c.childId, depth: box.depth + base, branchIndex: box.branchIndex);
      final p = Path()..moveTo(c.from.x, c.from.y);
      final (c1, c2) = connectorControlPoints(c);
      if (c1 == null) {
        p.lineTo(c.to.x, c.to.y);
      } else {
        p.cubicTo(c1.x, c1.y, c2!.x, c2.y, c.to.x, c.to.y);
      }
      final w = box.depth == 1 ? lineWidth * 1.5 : lineWidth;
      canvas.drawPath(
        p,
        Paint()
          ..color = _c(st.branch).withValues(alpha: dragged.contains(c.childId) ? 0.3 : 1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round,
      );
    }

    // Semantic relationships.
    for (final r in map.relationships.values) {
      final a = layout.boxes[r.sourceId], b = layout.boxes[r.targetId];
      if (a == null || b == null) continue;
      if (!a.rect.union(b.rect).inflate(80).overlaps(visible)) continue;
      _paintRelationship(canvas, r, a.rect, b.rect);
    }

    // Nodes.
    for (final box in cull ? layout.boxesIn(visible) : layout.boxes.values) {
      final n = map.node(box.id);
      if (n == null) continue;
      _paintNode(canvas, n, box, base, faded: dragged.contains(box.id));
    }

    _paintOverlay(canvas);
  }

  void _paintRelationship(Canvas canvas, MindMapRelationship r, Rect2 a, Rect2 b) {
    final color = r.style.color == null ? const Color(0xFF757575) : _c(r.style.color!);
    final (from, ctrl, to) = relationshipCurve(a, b);
    final path = Path()
      ..moveTo(from.x, from.y)
      ..quadraticBezierTo(ctrl.x, ctrl.y, to.x, to.y);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final line = r.style.line ?? LineStyle.dashed;
    canvas.drawPath(line == LineStyle.solid ? path : dashed(path, line == LineStyle.dashed ? 6 : 1.5, line == LineStyle.dashed ? 4 : 3), paint);
    final arrow = r.style.arrow ?? ArrowStyle.end;
    if (arrow != ArrowStyle.none) _arrow(canvas, ctrl, to, color);
    if (arrow == ArrowStyle.both) _arrow(canvas, ctrl, from, color);
    if (r.label.isNotEmpty) {
      final mid = Offset(0.25 * from.x + 0.5 * ctrl.x + 0.25 * to.x, 0.25 * from.y + 0.5 * ctrl.y + 0.25 * to.y);
      final tp = TextPainter(
        text: TextSpan(text: r.label, style: viewTheme.textStyle.copyWith(fontSize: 12, color: color)),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: 160);
      final rect = Rect.fromCenter(center: mid, width: tp.width + 10, height: tp.height + 4);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)), Paint()..color = _c(map.theme.background).withValues(alpha: 0.9));
      tp.paint(canvas, rect.topLeft + const Offset(5, 2));
    }
  }

  void _arrow(Canvas canvas, Point2 from, Point2 tip, Color color) {
    final a = math.atan2(tip.y - from.y, tip.x - from.x);
    const len = 9.0, spread = 0.45;
    final p = Path()
      ..moveTo(tip.x, tip.y)
      ..lineTo(tip.x - len * math.cos(a - spread), tip.y - len * math.sin(a - spread))
      ..lineTo(tip.x - len * math.cos(a + spread), tip.y - len * math.sin(a + spread))
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _paintNode(Canvas canvas, MindMapNode n, NodeBox box, int base, {bool faded = false}) {
    final st = resolveNodeStyle(map, n.id, depth: box.depth + base, branchIndex: box.branchIndex);
    final r = Rect.fromLTWH(box.rect.left, box.rect.top, box.rect.width, box.rect.height);
    final alpha = faded ? 0.35 : 1.0;
    final fill = Paint()..color = _c(st.background).withValues(alpha: _c(st.background).a * alpha);
    final border = Paint()
      ..color = _c(st.border).withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = box.depth == 0 ? 2 : 1.5;

    if (highlighted.contains(n.id)) {
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(5), const Radius.circular(10)), Paint()..color = viewTheme.searchHit);
    }
    final shape = _shapePath(st.shape, r);
    if (st.background.alpha > 0) canvas.drawPath(shape, fill);
    switch (st.shape) {
      case NodeShape.underline:
        canvas.drawLine(r.bottomLeft, r.bottomRight, Paint()
          ..color = _c(st.branch).withValues(alpha: alpha)
          ..strokeWidth = map.theme.lineWidth.toDouble()
          ..strokeCap = StrokeCap.round);
      case NodeShape.none:
        break;
      default:
        if (st.borderStyle != NodeBorderStyle.none) {
          canvas.drawPath(st.borderStyle == NodeBorderStyle.solid ? shape : dashed(shape, st.borderStyle == NodeBorderStyle.dashed ? 5 : 1.5, st.borderStyle == NodeBorderStyle.dashed ? 3 : 2.5), border);
        }
    }
    if (selected.contains(n.id)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.inflate(3), const Radius.circular(10)),
        Paint()
          ..color = viewTheme.selection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 / zoom.clamp(0.5, 2),
      );
    }
    // Level of detail: text smaller than about 5 screen pixels cannot be
    // read, and painting thousands of paragraphs is what makes a zoomed-out
    // frame slow; draw a bar in the text colour instead.
    final screenText = zoom * (sizer.baseStyle.fontSize ?? 14) * st.fontScale;
    if (n.id != editingId && screenText < 5) {
      final pad = sizer.padding;
      final bar = Rect.fromLTRB(r.left + pad.left, r.center.dy - r.height * 0.15, r.right - pad.right, r.center.dy + r.height * 0.15);
      canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)), Paint()..color = _c(st.text).withValues(alpha: 0.45 * alpha));
    } else if (n.id != editingId) {
      final tp = sizer.painterFor(n, box.depth + base);
      final pad = sizer.padding;
      if (faded) {
        canvas.saveLayer(r.inflate(2), Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
        tp.paint(canvas, Offset(r.left + pad.left, r.top + pad.top));
        canvas.restore();
      } else {
        tp.paint(canvas, Offset(r.left + pad.left, r.top + pad.top));
      }
    }
    final markers = <String>[
      if (n.notes.isNotEmpty) '✎',
      if (n.references.isNotEmpty) '🔗',
    ];
    if (markers.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(text: markers.join(' '), style: TextStyle(fontSize: 10, color: _c(st.text).withValues(alpha: 0.7))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(r.right - tp.width - 3, r.top - tp.height + 2));
    }
    if (box.hiddenDescendants > 0) {
      final c = switch (box.direction) {
        BranchDirection.left => Offset(r.left - 11, r.center.dy),
        BranchDirection.down => Offset(r.center.dx, r.bottom + 11),
        _ => Offset(r.right + 11, r.center.dy),
      };
      canvas.drawCircle(c, 9, Paint()..color = _c(map.theme.background));
      canvas.drawCircle(c, 9, Paint()
        ..color = _c(st.branch)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
      final tp = TextPainter(
        text: TextSpan(text: box.hiddenDescendants > 99 ? '99+' : '${box.hiddenDescendants}', style: TextStyle(fontSize: 9, color: _c(st.branch), fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  static Path _shapePath(NodeShape shape, Rect r) => switch (shape) {
        NodeShape.rectangle => Path()..addRect(r),
        NodeShape.ellipse => Path()..addOval(r),
        NodeShape.pill => Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2))),
        NodeShape.underline || NodeShape.none => Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(4))),
        NodeShape.roundedRectangle => Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(8))),
      };

  void _paintOverlay(Canvas canvas) {
    final drop = overlay.drop;
    if (drop != null) {
      final box = layout.boxes[drop.nodeId];
      if (box != null) {
        final r = Rect.fromLTWH(box.rect.left, box.rect.top, box.rect.width, box.rect.height);
        final p = Paint()
          ..color = viewTheme.dropTarget
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3;
        final vertical = box.direction != BranchDirection.down;
        switch (drop.place) {
          case DropPlace.inside:
            canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(4), const Radius.circular(10)), p);
          case DropPlace.before:
            vertical ? canvas.drawLine(r.topLeft - const Offset(0, 6), r.topRight - const Offset(0, 6), p) : canvas.drawLine(r.topLeft - const Offset(6, 0), r.bottomLeft - const Offset(6, 0), p);
          case DropPlace.after:
            vertical ? canvas.drawLine(r.bottomLeft + const Offset(0, 6), r.bottomRight + const Offset(0, 6), p) : canvas.drawLine(r.topRight + const Offset(6, 0), r.bottomRight + const Offset(6, 0), p);
        }
      }
    }
    final at = overlay.dragAt;
    if (at != null && overlay.dragIds.isNotEmpty) {
      final n = map.node(overlay.dragIds.first);
      final box = layout.boxes[overlay.dragIds.first];
      if (n != null && box != null) {
        final r = Rect.fromCenter(center: Offset(at.x, at.y), width: box.rect.width, height: box.rect.height);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), Paint()..color = viewTheme.selection.withValues(alpha: 0.15));
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), Paint()
          ..color = viewTheme.selection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
        final tp = sizer.painterFor(n, box.depth + (map.depthOf(layout.rootId) ?? 0));
        tp.paint(canvas, r.topLeft + Offset(sizer.padding.left, sizer.padding.top));
        if (overlay.dragIds.length > 1) {
          final badge = TextPainter(text: TextSpan(text: '+${overlay.dragIds.length - 1}', style: TextStyle(fontSize: 11, color: viewTheme.selection)), textDirection: TextDirection.ltr)..layout();
          badge.paint(canvas, r.topRight + const Offset(4, -12));
        }
      }
    }
    final from = overlay.linkFrom == null ? null : layout.boxes[overlay.linkFrom!];
    final to = overlay.linkTo;
    if (from != null && to != null) {
      final p = Path()
        ..moveTo(from.rect.center.x, from.rect.center.y)
        ..lineTo(to.x, to.y);
      canvas.drawPath(dashed(p, 6, 4), Paint()
        ..color = viewTheme.linkPreview
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(MindMapPainter old) =>
      old.map != map ||
      old.layout != layout ||
      old.zoom != zoom ||
      old.pan != pan ||
      old.selected != selected ||
      old.highlighted.length != highlighted.length ||
      !old.highlighted.containsAll(highlighted) ||
      old.editingId != editingId ||
      old.overlay != overlay ||
      old.viewTheme != viewTheme;
}

/// [source] as dashes of [on] with gaps of [off].
Path dashed(Path source, double on, double off) {
  final out = Path();
  for (final ui.PathMetric m in source.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      out.addPath(m.extractPath(d, math.min(d + on, m.length)), Offset.zero);
      d += on + off;
    }
  }
  return out;
}
