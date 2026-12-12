import 'dart:math' as math;

import '../layout/geometry.dart';
import '../layout/layout.dart';
import '../model/mind_map.dart';
import '../model/style.dart';
import '../render/resolved_style.dart';
import 'report.dart';

/// Writes a laid-out map as an SVG image (vector, text kept as text).
///
/// The text of each node is given as [lines] (how the host's text engine
/// broke it), so the image matches the screen. Without them each line of
/// the text is written as it is.
final class SvgExporter {
  const SvgExporter({this.fontFamily = 'Inter, Noto Sans, Segoe UI, Roboto, sans-serif', this.baseFontSize = 14, this.padding = 32});
  final String fontFamily;
  final double baseFontSize;
  final double padding;

  ExportResult<String> export(MindMap map, MindMapLayout layout, {Map<String, List<String>> lines = const {}}) {
    final notes = NoteCollector();
    final b = layout.bounds.inflate(padding);
    final out = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<svg xmlns="http://www.w3.org/2000/svg" viewBox="${_n(b.left)} ${_n(b.top)} ${_n(b.width)} ${_n(b.height)}" '
          'width="${_n(b.width)}" height="${_n(b.height)}" font-family="${_esc(fontFamily)}">')
      ..writeln('<title>${_esc(map.title)}</title>')
      ..writeln('<rect x="${_n(b.left)}" y="${_n(b.top)}" width="${_n(b.width)}" height="${_n(b.height)}" fill="${_rgb(map.theme.background)}"/>')
      ..writeln('<defs><marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
          '<path d="M0,0 L10,5 L0,10 z" fill="context-stroke"/></marker></defs>');

    out.writeln('<g fill="none" stroke-linecap="round">');
    for (final c in layout.connectors) {
      final st = resolveNodeStyle(map, c.childId, branchIndex: layout.boxes[c.childId]!.branchIndex);
      out.writeln('<path d="${connectorPath(c)}" stroke="${_rgb(st.branch)}"${_opacity(st.branch, 'stroke')} '
          'stroke-width="${map.theme.lineWidth}"/>');
    }
    out.writeln('</g>');

    out.writeln('<g fill="none" stroke-width="1.5">');
    for (final r in (map.relationships.values.toList()..sort((a, b) => a.id.compareTo(b.id)))) {
      final s = layout.boxes[r.sourceId], t = layout.boxes[r.targetId];
      if (s == null || t == null) {
        notes.add(NoteLevel.info, 'svg.hiddenLink', 'a link to a node inside a folded branch was not drawn');
        continue;
      }
      final color = r.style.color ?? const ArgbColor(0xFF757575);
      final dash = switch (r.style.line ?? LineStyle.dashed) { LineStyle.solid => '', LineStyle.dashed => ' stroke-dasharray="6 4"', LineStyle.dotted => ' stroke-dasharray="1.5 3"' };
      final arrow = r.style.arrow ?? ArrowStyle.end;
      final markers = switch (arrow) {
        ArrowStyle.none => '',
        ArrowStyle.end => ' marker-end="url(#arrow)"',
        ArrowStyle.both => ' marker-start="url(#arrow)" marker-end="url(#arrow)"',
      };
      final (path, mid) = relationshipPath(s.rect, t.rect);
      out.writeln('<path d="$path" stroke="${_rgb(color)}"$dash$markers/>');
      if (r.label.isNotEmpty) {
        out.writeln('<text x="${_n(mid.x)}" y="${_n(mid.y - 4)}" text-anchor="middle" font-size="${_n(baseFontSize * 0.85)}" '
            'fill="${_rgb(color)}">${_esc(r.label)}</text>');
      }
    }
    out.writeln('</g>');

    for (final box in layout.boxes.values) {
      final n = map.node(box.id)!;
      final st = resolveNodeStyle(map, box.id, branchIndex: box.branchIndex);
      final r = box.rect;
      out.writeln('<g>');
      final stroke = st.borderStyle == NodeBorderStyle.none ? 'none' : _rgb(st.border);
      final dash = switch (st.borderStyle) { NodeBorderStyle.dashed => ' stroke-dasharray="5 3"', NodeBorderStyle.dotted => ' stroke-dasharray="1.5 2.5"', _ => '' };
      final fill = st.background.alpha == 0 ? 'none' : _rgb(st.background);
      final fo = _opacity(st.background, 'fill');
      switch (st.shape) {
        case NodeShape.rectangle:
          out.writeln('<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" height="${_n(r.height)}" fill="$fill"$fo stroke="$stroke"$dash/>');
        case NodeShape.roundedRectangle:
          out.writeln('<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" height="${_n(r.height)}" rx="8" fill="$fill"$fo stroke="$stroke"$dash/>');
        case NodeShape.pill:
          out.writeln('<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" height="${_n(r.height)}" rx="${_n(r.height / 2)}" fill="$fill"$fo stroke="$stroke"$dash/>');
        case NodeShape.ellipse:
          out.writeln('<ellipse cx="${_n(r.center.x)}" cy="${_n(r.center.y)}" rx="${_n(r.width / 2)}" ry="${_n(r.height / 2)}" fill="$fill"$fo stroke="$stroke"$dash/>');
        case NodeShape.underline:
          if (fill != 'none') out.writeln('<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" height="${_n(r.height)}" rx="4" fill="$fill"$fo/>');
          out.writeln('<line x1="${_n(r.left)}" y1="${_n(r.bottom)}" x2="${_n(r.right)}" y2="${_n(r.bottom)}" stroke="${_rgb(st.branch)}" stroke-width="${map.theme.lineWidth}"/>');
        case NodeShape.none:
          if (fill != 'none') out.writeln('<rect x="${_n(r.left)}" y="${_n(r.top)}" width="${_n(r.width)}" height="${_n(r.height)}" fill="$fill"$fo/>');
      }
      final textLines = lines[box.id] ?? (n.text.isEmpty ? const [''] : n.text.split('\n'));
      final size = baseFontSize * st.fontScale;
      final lh = size * 1.4;
      final top = r.center.y - lh * textLines.length / 2 + size * 1.0;
      final (anchor, x) = switch (st.align) {
        TextAlignment.start => ('start', r.left + 12),
        TextAlignment.center => ('middle', r.center.x),
        TextAlignment.end => ('end', r.right - 12),
      };
      out.write('<text x="${_n(x)}" y="${_n(top)}" font-size="${_n(size)}" fill="${_rgb(st.text)}" text-anchor="$anchor"'
          '${st.bold ? ' font-weight="700"' : ''}${st.italic ? ' font-style="italic"' : ''}>');
      for (var i = 0; i < textLines.length; i++) {
        final prefix = i == 0 && st.icon != null ? '${st.icon} ' : '';
        out.write('<tspan x="${_n(x)}" dy="${i == 0 ? 0 : _n(lh)}">${_esc(prefix + textLines[i])}</tspan>');
      }
      out.writeln('</text>');
      if (box.hiddenDescendants > 0) {
        final cx = switch (box.direction) { BranchDirection.left => r.left - 10, BranchDirection.down => r.center.x, _ => r.right + 10 };
        final cy = box.direction == BranchDirection.down ? r.bottom + 10 : r.center.y;
        out.writeln('<circle cx="${_n(cx)}" cy="${_n(cy)}" r="9" fill="${_rgb(map.theme.background)}" stroke="${_rgb(st.branch)}"/>'
            '<text x="${_n(cx)}" y="${_n(cy + 3.5)}" font-size="9" text-anchor="middle" fill="${_rgb(st.branch)}">${box.hiddenDescendants}</text>');
      }
      out.writeln('</g>');
      if (n.notes.isNotEmpty) notes.add(NoteLevel.info, 'svg.notes', 'notes are not drawn in the image');
    }
    out.writeln('</svg>');
    return ExportResult(out.toString(), notes: notes.notes);
  }
}

/// The SVG path of a parent-child line: an S-curve for tree layouts, a
/// straight line for the radial one. Shared with painters through
/// [connectorControlPoints].
String connectorPath(Connector c) {
  final (p1, p2) = connectorControlPoints(c);
  if (p1 == null) return 'M${_n(c.from.x)},${_n(c.from.y)} L${_n(c.to.x)},${_n(c.to.y)}';
  return 'M${_n(c.from.x)},${_n(c.from.y)} C${_n(p1.x)},${_n(p1.y)} ${_n(p2!.x)},${_n(p2.y)} ${_n(c.to.x)},${_n(c.to.y)}';
}

/// The two control points of a cubic curve from [Connector.from] to
/// [Connector.to]; nulls for a straight line.
(Point2?, Point2?) connectorControlPoints(Connector c) {
  switch (c.direction) {
    case BranchDirection.right:
    case BranchDirection.left:
      final mx = (c.from.x + c.to.x) / 2;
      return (Point2(mx, c.from.y), Point2(mx, c.to.y));
    case BranchDirection.down:
      final my = (c.from.y + c.to.y) / 2;
      return (Point2(c.from.x, my), Point2(c.to.x, my));
    case BranchDirection.outward:
      return (null, null);
  }
}

/// A gentle arc between the borders of two boxes, and its middle (for the
/// label). Shared with painters.
(String, Point2) relationshipPath(Rect2 a, Rect2 b) {
  final (from, ctrl, to) = relationshipCurve(a, b);
  final mid = Point2(0.25 * from.x + 0.5 * ctrl.x + 0.25 * to.x, 0.25 * from.y + 0.5 * ctrl.y + 0.25 * to.y);
  return ('M${_n(from.x)},${_n(from.y)} Q${_n(ctrl.x)},${_n(ctrl.y)} ${_n(to.x)},${_n(to.y)}', mid);
}

/// Start, control point and end of the quadratic arc between two boxes.
(Point2, Point2, Point2) relationshipCurve(Rect2 a, Rect2 b) {
  final ca = a.center, cb = b.center;
  final from = _edgePoint(a, cb), to = _edgePoint(b, ca);
  final mx = (from.x + to.x) / 2, my = (from.y + to.y) / 2;
  final dx = to.x - from.x, dy = to.y - from.y;
  final len = math.sqrt(dx * dx + dy * dy);
  final bend = math.min(80.0, len * 0.25);
  final ctrl = len == 0 ? Point2(mx, my) : Point2(mx - dy / len * bend, my + dx / len * bend);
  return (from, ctrl, to);
}

/// Where the line from the centre of [r] towards [toward] leaves [r].
Point2 _edgePoint(Rect2 r, Point2 toward) {
  final c = r.center;
  final dx = toward.x - c.x, dy = toward.y - c.y;
  if (dx == 0 && dy == 0) return c;
  final sx = dx == 0 ? double.infinity : (r.width / 2) / dx.abs();
  final sy = dy == 0 ? double.infinity : (r.height / 2) / dy.abs();
  final s = math.min(sx, sy);
  return Point2(c.x + dx * s, c.y + dy * s);
}

String _n(double v) {
  final r = (v * 10).roundToDouble() / 10;
  return r == r.truncateToDouble() ? r.toInt().toString() : r.toStringAsFixed(1);
}

String _rgb(ArgbColor c) => c.toRgbHex();
String _opacity(ArgbColor c, String what) => c.alpha == 255 ? '' : ' $what-opacity="${(c.alpha / 255).toStringAsFixed(2)}"';
String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
