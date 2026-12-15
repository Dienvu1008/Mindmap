import 'dart:math' as math;

import '../model/layout_config.dart';
import '../model/mind_map.dart';
import '../model/node.dart';
import 'geometry.dart';

/// Gives the size of a node's box. A Flutter host measures text; tests and
/// headless exports can use [EstimatedNodeSizer].
abstract interface class NodeSizer {
  Size2 sizeOf(MindMapNode node, int depth);
}

/// A deterministic estimate from the text length, for tests, servers and
/// exports without a text engine.
final class EstimatedNodeSizer implements NodeSizer {
  const EstimatedNodeSizer({this.fontSize = 14, this.maxLineChars = 28, this.paddingX = 12, this.paddingY = 8});
  final double fontSize;
  final int maxLineChars;
  final double paddingX;
  final double paddingY;

  @override
  Size2 sizeOf(MindMapNode node, int depth) {
    final scale = (node.style.fontScale ?? (depth == 0 ? 140 : depth == 1 ? 110 : 100)) / 100;
    var lines = 0, widest = 0;
    for (final line in (node.text.isEmpty ? ' ' : node.text).split('\n')) {
      final n = line.isEmpty ? 1 : line.length;
      lines += (n + maxLineChars - 1) ~/ maxLineChars;
      widest = math.max(widest, math.min(n, maxLineChars));
    }
    final icon = node.style.icon == null ? 0 : 1.4;
    return Size2(
      ((widest + icon) * fontSize * 0.6 * scale + 2 * paddingX).ceilToDouble(),
      (lines * fontSize * 1.4 * scale + 2 * paddingY).ceilToDouble(),
    );
  }
}

/// Which way a node's branch grows from its parent.
enum BranchDirection { right, left, down, outward }

/// A node placed on the canvas.
final class NodeBox {
  const NodeBox({
    required this.id,
    required this.rect,
    required this.depth,
    required this.direction,
    this.branchIndex,
    this.hiddenDescendants = 0,
  });
  final String id;
  final Rect2 rect;
  final int depth;

  /// The way this node's children grow.
  final BranchDirection direction;

  /// The first-level branch it belongs to (null for the root).
  final int? branchIndex;

  /// Nodes under it that are not shown (it is collapsed).
  final int hiddenDescendants;
}

/// The line from a parent to a child, between two anchor points.
final class Connector {
  Connector({required this.parentId, required this.childId, required this.from, required this.to, required this.direction});
  final String parentId;
  final String childId;
  final Point2 from;
  final Point2 to;
  final BranchDirection direction;

  /// The box around the line (its curve stays within its two ends).
  late final Rect2 bounds = Rect2.fromLTRB(
    math.min(from.x, to.x),
    math.min(from.y, to.y),
    math.max(from.x, to.x),
    math.max(from.y, to.y),
  );
}

/// Where every shown node of a map is. Coordinates are relative to the
/// root (which sits at the origin), so the root does not move as nodes are
/// added. Pure data: positions are never stored in the map.
final class MindMapLayout {
  MindMapLayout._(this.type, this.rootId, this.boxes, this.connectors, this.bounds);

  final LayoutType type;
  final String rootId;

  /// Shown nodes only (descendants of collapsed nodes are left out).
  final Map<String, NodeBox> boxes;
  final List<Connector> connectors;
  final Rect2 bounds;

  static const _cell = 256.0;
  late final Map<(int, int), List<NodeBox>> _grid = _buildGrid();

  Map<(int, int), List<NodeBox>> _buildGrid() {
    final g = <(int, int), List<NodeBox>>{};
    for (final b in boxes.values) {
      for (var cx = (b.rect.left / _cell).floor(); cx <= (b.rect.right / _cell).floor(); cx++) {
        for (var cy = (b.rect.top / _cell).floor(); cy <= (b.rect.bottom / _cell).floor(); cy++) {
          (g[(cx, cy)] ??= []).add(b);
        }
      }
    }
    return g;
  }

  /// The topmost node at [p] (deepest first when boxes touch), or null.
  NodeBox? hitTest(Point2 p, {double slop = 0}) {
    final cands = _grid[((p.x / _cell).floor(), (p.y / _cell).floor())] ?? const [];
    NodeBox? best;
    for (final b in cands) {
      if (b.rect.inflate(slop).contains(p) && (best == null || b.depth > best.depth)) best = b;
    }
    if (best == null && slop > 0) {
      // A slop can reach into a neighbouring cell.
      for (final b in boxes.values) {
        if (b.rect.inflate(slop).contains(p) && (best == null || b.depth > best.depth)) best = b;
      }
    }
    return best;
  }

  late final Map<(int, int), List<Connector>> _lineGrid = _buildLineGrid();

  /// Lines whose box covers more than this many cells are kept in one list
  /// checked directly (radial layouts have large diagonal boxes).
  static const _maxCellsPerLine = 256;
  final _longLines = <Connector>[];

  Map<(int, int), List<Connector>> _buildLineGrid() {
    final g = <(int, int), List<Connector>>{};
    for (final c in connectors) {
      final b = c.bounds;
      final x0 = (b.left / _cell).floor(), x1 = (b.right / _cell).floor();
      final y0 = (b.top / _cell).floor(), y1 = (b.bottom / _cell).floor();
      if ((x1 - x0 + 1) * (y1 - y0 + 1) > _maxCellsPerLine) {
        _longLines.add(c);
        continue;
      }
      for (var cx = x0; cx <= x1; cx++) {
        for (var cy = y0; cy <= y1; cy++) {
          (g[(cx, cy)] ??= []).add(c);
        }
      }
    }
    return g;
  }

  /// The parent-child lines whose box touches [r], each once (for drawing
  /// only what is on screen without visiting every line).
  List<Connector> connectorsIn(Rect2 r) {
    final lines = _lineGrid; // building the grid also fills _longLines
    final seen = <Connector>{
      for (final c in _longLines)
        if (c.bounds.inflate(2).overlaps(r)) c,
    };
    for (var cx = (r.left / _cell).floor(); cx <= (r.right / _cell).floor(); cx++) {
      for (var cy = (r.top / _cell).floor(); cy <= (r.bottom / _cell).floor(); cy++) {
        for (final c in lines[(cx, cy)] ?? const <Connector>[]) {
          if (c.bounds.inflate(2).overlaps(r)) seen.add(c);
        }
      }
    }
    return seen.toList();
  }

  /// The boxes that touch [r] (for drawing only what is on screen).
  Iterable<NodeBox> boxesIn(Rect2 r) sync* {
    final seen = <String>{};
    for (var cx = (r.left / _cell).floor(); cx <= (r.right / _cell).floor(); cx++) {
      for (var cy = (r.top / _cell).floor(); cy <= (r.bottom / _cell).floor(); cy++) {
        for (final b in _grid[(cx, cy)] ?? const <NodeBox>[]) {
          if (seen.add(b.id) && (b.rect.overlaps(r) || r.contains(b.rect.center))) yield b;
        }
      }
    }
  }
}

/// Lays out [map].
///
/// The result depends only on the map's tree (order of children included),
/// [collapsed], [config] (default: the map's layout) and the sizes from
/// [sizer], so equal input always gives an equal layout. With [focusId]
/// only that node's branch is laid out, with it in the root's place.
///
/// Tree layouts give each subtree its own band across the growth
/// direction, so no two boxes overlap and no line crosses a box or
/// another line. The radial layout keeps the circles around boxes apart.
MindMapLayout computeLayout(
  MindMap map, {
  Set<String> collapsed = const {},
  NodeSizer sizer = const EstimatedNodeSizer(),
  LayoutConfiguration? config,
  String? focusId,
}) {
  final cfg = config ?? map.layout;
  final rootId = focusId != null && map.contains(focusId) ? focusId : map.rootId;
  final rootDepth = map.depthOf(rootId) ?? 0;
  // Shown tree, in preorder, with sizes.
  final kids = <String, List<String>>{};
  final sizes = <String, Size2>{};
  final depth = <String, int>{};
  final hidden = <String, int>{};
  final order = <String>[];
  final stack = <String>[rootId];
  depth[rootId] = 0;
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    order.add(id);
    final n = map.node(id)!;
    sizes[id] = sizer.sizeOf(n, depth[id]! + rootDepth);
    final children = map.childrenOf(id);
    if (collapsed.contains(id) && children.isNotEmpty) {
      hidden[id] = map.subtreeIds(id).length - 1;
      kids[id] = const [];
      continue;
    }
    kids[id] = [for (final c in children) c.id];
    for (var i = children.length - 1; i >= 0; i--) {
      depth[children[i].id] = depth[id]! + 1;
      stack.add(children[i].id);
    }
  }
  // Branch colour index, passed down from the first level (preorder visits
  // parents first), instead of walking up from every node.
  final branchOf = <String, int?>{};
  final rootChildren = {for (final (i, c) in map.childrenOf(map.rootId).indexed) c.id: i};
  for (final id in order) {
    if (id == map.rootId) {
      branchOf[id] = null;
    } else if (rootChildren.containsKey(id)) {
      branchOf[id] = rootChildren[id];
    } else {
      final p = map.node(id)!.parentId!;
      branchOf[id] = branchOf.containsKey(p) ? branchOf[p] : map.branchIndexOf(id);
    }
  }

  final ctx = _Ctx(cfg, kids, sizes, depth, hidden, branchOf, order);
  final placed = switch (cfg.type) {
    LayoutType.leftToRight => ctx.tree(rootId, kids[rootId]!, horizontal: true, mirror: false),
    LayoutType.rightToLeft => ctx.tree(rootId, kids[rootId]!, horizontal: true, mirror: true),
    LayoutType.topToBottom => ctx.tree(rootId, kids[rootId]!, horizontal: false, mirror: false),
    LayoutType.balanced => ctx.balanced(rootId),
    LayoutType.radial => ctx.radial(rootId),
  };
  var bounds = placed.boxes[rootId]!.rect;
  for (final b in placed.boxes.values) {
    bounds = bounds.union(b.rect);
  }
  return MindMapLayout._(cfg.type, rootId, placed.boxes, placed.connectors, bounds);
}

final class _Placed {
  _Placed(this.boxes, this.connectors);
  final Map<String, NodeBox> boxes;
  final List<Connector> connectors;
}

final class _Ctx {
  _Ctx(this.cfg, this.kids, this.sizes, this.depth, this.hidden, this.branchOf, this.order);
  final LayoutConfiguration cfg;
  final Map<String, List<String>> kids;
  final Map<String, Size2> sizes;
  final Map<String, int> depth;
  final Map<String, int> hidden;
  final Map<String, int?> branchOf;
  final List<String> order;

  double get gapMain => cfg.horizontalSpacing.toDouble();
  double get gapCross => cfg.verticalSpacing.toDouble();

  /// A tree growing along the main axis (x when [horizontal]), its root's
  /// main-axis start at 0 and its cross-axis centre at 0. [tops] are the
  /// root's children to lay out (the balanced layout passes one side).
  /// [mirror] flips the main axis.
  _Placed tree(String rootId, List<String> tops, {required bool horizontal, required bool mirror}) {
    double main(Size2 s) => horizontal ? s.width : s.height;
    double cross(Size2 s) => horizontal ? s.height : s.width;

    // Post-order: the band (cross extent) of each subtree.
    final band = <String, double>{};
    final childBand = <String, double>{};
    List<String> childrenOf(String id) => id == rootId ? tops : kids[id]!;
    final post = <String>[];
    final st = <String>[rootId];
    while (st.isNotEmpty) {
      final id = st.removeLast();
      post.add(id);
      st.addAll(childrenOf(id));
    }
    for (final id in post.reversed) {
      final cs = childrenOf(id);
      var sum = 0.0;
      for (final c in cs) {
        sum += band[c]!;
      }
      if (cs.length > 1) sum += gapCross * (cs.length - 1);
      childBand[id] = sum;
      band[id] = math.max(cross(sizes[id]!), sum);
    }

    // Pre-order: positions in (main, cross) space.
    final mainStart = <String, double>{rootId: 0};
    final crossTop = <String, double>{rootId: -band[rootId]! / 2};
    final crossCenter = <String, double>{};
    final pre = <String>[rootId];
    for (var i = 0; i < pre.length; i++) {
      final id = pre[i];
      final top = crossTop[id]!;
      final b = band[id]!;
      final cb = childBand[id]!;
      final aligned = cfg.parentAlignment == ParentAlignment.start;
      final blockTop = aligned ? top : top + (b - cb) / 2;
      crossCenter[id] = aligned ? top + cross(sizes[id]!) / 2 : top + b / 2;
      var at = blockTop;
      final childMain = mainStart[id]! + main(sizes[id]!) + gapMain;
      for (final c in childrenOf(id)) {
        mainStart[c] = childMain;
        crossTop[c] = at;
        at += band[c]! + gapCross;
        pre.add(c);
      }
    }

    final dir = horizontal ? (mirror ? BranchDirection.left : BranchDirection.right) : BranchDirection.down;
    Rect2 rectOf(String id) {
      final s = sizes[id]!;
      final m0 = mainStart[id]!;
      final c0 = crossCenter[id]! - cross(s) / 2;
      final m = mirror ? -m0 - main(s) : m0;
      return horizontal ? Rect2(m, c0, s.width, s.height) : Rect2(c0, m, s.width, s.height);
    }

    final boxes = <String, NodeBox>{};
    final lines = <Connector>[];
    for (final id in pre) {
      boxes[id] = NodeBox(
        id: id,
        rect: rectOf(id),
        depth: depth[id]!,
        direction: dir,
        branchIndex: branchOf[id],
        hiddenDescendants: hidden[id] ?? 0,
      );
    }
    for (final id in pre) {
      final p = boxes[id]!.rect;
      for (final c in childrenOf(id)) {
        final r = boxes[c]!.rect;
        lines.add(Connector(
          parentId: id,
          childId: c,
          from: horizontal ? (mirror ? p.centerLeft : p.centerRight) : p.bottomCenter,
          to: horizontal ? (mirror ? r.centerRight : r.centerLeft) : r.topCenter,
          direction: dir,
        ));
      }
    }
    return _Placed(boxes, lines);
  }

  /// First-level branches split between the right and the left side so the
  /// two bands are about as tall; the first ones go right.
  _Placed balanced(String rootId) {
    final tops = kids[rootId]!;
    if (tops.isEmpty) return tree(rootId, tops, horizontal: true, mirror: false);
    // Subtree bands, measured with a throwaway layout of each side.
    final probe = tree(rootId, tops, horizontal: true, mirror: false);
    double bandOf(String id) {
      var lo = double.infinity, hi = -double.infinity;
      final st = [id];
      while (st.isNotEmpty) {
        final x = st.removeLast();
        final r = probe.boxes[x]!.rect;
        lo = math.min(lo, r.top);
        hi = math.max(hi, r.bottom);
        st.addAll(kids[x]!);
      }
      return hi - lo;
    }

    final total = tops.fold(0.0, (s, id) => s + bandOf(id));
    final right = <String>[], left = <String>[];
    var acc = 0.0;
    for (final id in tops) {
      if (right.isEmpty || acc + bandOf(id) / 2 <= total / 2) {
        right.add(id);
        acc += bandOf(id);
      } else {
        left.add(id);
      }
    }
    final r = tree(rootId, right, horizontal: true, mirror: false);
    if (left.isEmpty) return r;
    final l = tree(rootId, left, horizontal: true, mirror: true);
    // The root is placed by the right side; the left side's root box is the
    // same size, so shift the left side to share the root's box.
    final rootR = r.boxes[rootId]!.rect, rootL = l.boxes[rootId]!.rect;
    final dx = rootR.left - rootL.left, dy = rootR.top - rootL.top;
    final boxes = Map.of(r.boxes);
    for (final b in l.boxes.values) {
      if (b.id == rootId) continue;
      boxes[b.id] = NodeBox(
        id: b.id,
        rect: b.rect.shift(Point2(dx, dy)),
        depth: b.depth,
        direction: BranchDirection.left,
        branchIndex: b.branchIndex,
        hiddenDescendants: b.hiddenDescendants,
      );
    }
    final lines = [...r.connectors];
    for (final c in l.connectors) {
      lines.add(Connector(
        parentId: c.parentId,
        childId: c.childId,
        from: c.from + Point2(dx, dy),
        to: c.to + Point2(dx, dy),
        direction: BranchDirection.left,
      ));
    }
    return _Placed(boxes, lines);
  }

  /// Levels on rings around the root; each node gets a wedge of its
  /// parent's wedge, in proportion to the leaves under it.
  _Placed radial(String rootId) {
    final weight = <String, double>{};
    for (final id in order.reversed) {
      final cs = kids[id]!;
      weight[id] = cs.isEmpty ? 1 : cs.fold(0.0, (s, c) => s + weight[c]!);
    }
    final start = <String, double>{rootId: -math.pi / 2};
    final span = <String, double>{rootId: 2 * math.pi};
    for (final id in order) {
      final cs = kids[id]!;
      if (cs.isEmpty) continue;
      final total = cs.fold(0.0, (s, c) => s + weight[c]!);
      var a = start[id]!;
      for (final c in cs) {
        final w = span[id]! * weight[c]! / total;
        start[c] = a;
        span[c] = w;
        a += w;
      }
    }
    double ext(String id) {
      final s = sizes[id]!;
      return math.sqrt(s.width * s.width + s.height * s.height) / 2;
    }

    final maxDepth = order.fold(0, (m, id) => math.max(m, depth[id]!));
    final maxExt = List<double>.filled(maxDepth + 1, 0);
    for (final id in order) {
      maxExt[depth[id]!] = math.max(maxExt[depth[id]!], ext(id));
    }
    final radius = List<double>.filled(maxDepth + 1, 0);
    for (var d = 1; d <= maxDepth; d++) {
      var r = radius[d - 1] + maxExt[d - 1] + maxExt[d] + gapMain;
      for (final id in order) {
        if (depth[id] != d) continue;
        final half = math.min(span[id]!, math.pi) / 2;
        r = math.max(r, (ext(id) + gapCross / 2) / math.sin(half));
      }
      radius[d] = r;
    }
    final boxes = <String, NodeBox>{};
    final centers = <String, Point2>{};
    for (final id in order) {
      final d = depth[id]!;
      final angle = start[id]! + span[id]! / 2;
      final c = d == 0 ? Point2.zero : Point2(radius[d] * math.cos(angle), radius[d] * math.sin(angle));
      centers[id] = c;
      boxes[id] = NodeBox(
        id: id,
        rect: Rect2.fromCenter(c, sizes[id]!),
        depth: d,
        direction: BranchDirection.outward,
        branchIndex: branchOf[id],
        hiddenDescendants: hidden[id] ?? 0,
      );
    }
    final lines = <Connector>[
      for (final id in order)
        for (final c in kids[id]!)
          Connector(parentId: id, childId: c, from: centers[id]!, to: centers[c]!, direction: BranchDirection.outward),
    ];
    return _Placed(boxes, lines);
  }
}
