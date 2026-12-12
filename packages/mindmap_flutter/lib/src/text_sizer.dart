import 'package:flutter/painting.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

/// Measures nodes with Flutter's text engine and keeps the laid-out
/// paragraphs, so the painter draws exactly what was measured.
class FlutterNodeSizer implements NodeSizer {
  FlutterNodeSizer({
    required this.map,
    this.baseStyle = const TextStyle(fontSize: 14, height: 1.3),
    this.maxTextWidth = 240,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.textScaler = TextScaler.noScaling,
    this.textDirection = TextDirection.ltr,
  });

  /// The map being laid out (for theme styles); replace via [forMap].
  MindMap map;
  final TextStyle baseStyle;
  final double maxTextWidth;
  final EdgeInsets padding;
  final TextScaler textScaler;
  final TextDirection textDirection;

  final _cache = <String, _Measured>{};

  /// A sizer for another value of the same map that keeps the measurements
  /// still valid (the key holds everything that changes a size).
  FlutterNodeSizer forMap(MindMap next) {
    map = next;
    if (_cache.length > next.nodeCount * 3 + 256) _cache.clear();
    return this;
  }

  TextStyle styleFor(ResolvedNodeStyle s) => baseStyle.copyWith(
        fontSize: (baseStyle.fontSize ?? 14) * s.fontScale,
        fontWeight: s.bold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: s.italic ? FontStyle.italic : FontStyle.normal,
        color: Color(s.text.value),
      );

  static TextAlign alignOf(TextAlignment a) => switch (a) {
        TextAlignment.start => TextAlign.start,
        TextAlignment.center => TextAlign.center,
        TextAlignment.end => TextAlign.end,
      };

  _Measured _measure(MindMapNode node, int depth) {
    final st = resolveNodeStyle(map, node.id, depth: depth, branchIndex: 0);
    final text = '${st.icon == null ? '' : '${st.icon} '}${node.text.isEmpty ? ' ' : node.text}';
    final key = '$depth|${st.fontScale}|${st.bold}|${st.italic}|${st.align.name}|${st.text.value}|$text';
    final hit = _cache[key];
    if (hit != null) return hit;
    final tp = TextPainter(
      text: TextSpan(text: text, style: styleFor(st)),
      textAlign: alignOf(st.align),
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxTextWidth);
    final m = _Measured(tp, Size2(
      (tp.width + padding.horizontal).ceilToDouble(),
      (tp.height + padding.vertical).ceilToDouble(),
    ));
    _cache[key] = m;
    return m;
  }

  @override
  Size2 sizeOf(MindMapNode node, int depth) => _measure(node, depth).size;

  /// The paragraph to paint for [node] (measured at [depth]).
  TextPainter painterFor(MindMapNode node, int depth) => _measure(node, depth).painter;

  /// The text as the painter broke it into lines (for the SVG export).
  List<String> linesOf(MindMapNode node, int depth) {
    final tp = painterFor(node, depth);
    final text = (tp.text! as TextSpan).text!;
    final out = <String>[];
    for (final line in tp.computeLineMetrics()) {
      final start = tp.getPositionForOffset(Offset(0, line.baseline - line.ascent + 1)).offset;
      final end = tp.getPositionForOffset(Offset(tp.width + 1, line.baseline - line.ascent + 1)).offset;
      out.add(text.substring(start.clamp(0, text.length), end.clamp(0, text.length)).replaceAll('\n', ''));
    }
    // The icon is drawn by the exporter itself.
    final icon = resolveNodeStyle(map, node.id, depth: depth, branchIndex: 0).icon;
    if (icon != null && out.isNotEmpty && out.first.startsWith('$icon ')) out[0] = out.first.substring(icon.length + 1);
    return out;
  }

  void clear() => _cache.clear();
}

class _Measured {
  _Measured(this.painter, this.size);
  final TextPainter painter;
  final Size2 size;
}
