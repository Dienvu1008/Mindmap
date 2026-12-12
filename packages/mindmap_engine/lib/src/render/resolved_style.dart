import '../model/mind_map.dart';
import '../model/style.dart';

/// A node's look with nothing left to the theme: what a painter draws.
final class ResolvedNodeStyle {
  const ResolvedNodeStyle({
    required this.background,
    required this.text,
    required this.border,
    required this.branch,
    required this.shape,
    required this.borderStyle,
    required this.align,
    required this.bold,
    required this.italic,
    required this.fontScale,
    this.icon,
  });

  /// Fully transparent when the node has no fill.
  final ArgbColor background;
  final ArgbColor text;
  final ArgbColor border;

  /// The colour of the line that leads to this node.
  final ArgbColor branch;
  final NodeShape shape;
  final NodeBorderStyle borderStyle;
  final TextAlignment align;
  final bool bold;
  final bool italic;

  /// 1.0 is the base text size.
  final double fontScale;
  final String? icon;
}

/// The node's own style over the theme's style for its level, with its
/// branch colour for border and line. [depth] and [branchIndex] come from
/// the layout (or the map).
ResolvedNodeStyle resolveNodeStyle(MindMap map, String nodeId, {int? depth, int? branchIndex}) {
  final n = map.node(nodeId)!;
  final d = depth ?? map.depthOf(nodeId) ?? 0;
  final theme = map.theme;
  final s = theme.styleForDepth(d).merge(n.style);
  final bi = d == 0 ? null : (branchIndex ?? map.branchIndexOf(nodeId));
  final branch = bi == null ? (s.borderColor ?? const ArgbColor(0xFF607D8B)) : theme.branchColor(bi);
  return ResolvedNodeStyle(
    background: s.backgroundColor ?? const ArgbColor(0x00000000),
    text: s.textColor ?? const ArgbColor(0xFF212121),
    border: n.style.borderColor ?? s.borderColor ?? branch,
    branch: branch,
    shape: s.shape ?? NodeShape.roundedRectangle,
    borderStyle: s.border ?? NodeBorderStyle.solid,
    align: s.textAlign ?? (d == 0 ? TextAlignment.center : TextAlignment.start),
    bold: s.bold ?? false,
    italic: s.italic ?? false,
    fontScale: (s.fontScale ?? 100) / 100,
    icon: s.icon,
  );
}
