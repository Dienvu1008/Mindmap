import 'ids.dart';
import 'layout_config.dart';
import 'node.dart';
import 'order_key.dart';
import 'relationship.dart';
import 'theme.dart';

/// A whole mind map: one tree of [MindMapNode]s under [rootId], semantic
/// [MindMapRelationship]s between them, and the map's layout and theme.
///
/// Immutable. Every change is an `Edit` (see `edits.dart`) that produces a
/// new map, so the previous value stays valid for undo and comparison.
/// Indexes (children, depth) are computed once per value, on first use.
///
/// Version and timestamps of a stored copy belong to the host's record; the
/// optional [createdAt] / [updatedAt] are kept for standalone files.
final class MindMap {
  MindMap({
    required this.id,
    required this.title,
    this.description = '',
    required this.rootId,
    required Map<String, MindMapNode> nodes,
    Map<String, MindMapRelationship> relationships = const {},
    this.layout = LayoutConfiguration.standard,
    this.theme = MindMapTheme.classic,
    this.createdAt,
    this.updatedAt,
    Map<String, Object?> extensions = const {},
  })  : nodes = Map.unmodifiable(nodes),
        relationships = Map.unmodifiable(relationships),
        extensions = Map.unmodifiable(extensions);

  /// A map with only its root.
  factory MindMap.create({
    required String title,
    String? rootText,
    IdGenerator? ids,
    String? id,
    LayoutConfiguration layout = LayoutConfiguration.standard,
    MindMapTheme theme = MindMapTheme.classic,
    DateTime? now,
  }) {
    final gen = ids ?? RandomIdGenerator();
    final rootId = gen.newId();
    return MindMap(
      id: id ?? gen.newId(),
      title: title,
      rootId: rootId,
      nodes: {rootId: MindMapNode(id: rootId, parentId: null, orderKey: firstOrderKey, text: rootText ?? title)},
      layout: layout,
      theme: theme,
      createdAt: now?.toUtc(),
      updatedAt: now?.toUtc(),
    );
  }

  final String id;
  final String title;
  final String description;
  final String rootId;
  final Map<String, MindMapNode> nodes;
  final Map<String, MindMapRelationship> relationships;
  final LayoutConfiguration layout;
  final MindMapTheme theme;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Host or future-format data kept verbatim (JSON values only). Never
  /// interpreted by the engine and never dropped.
  final Map<String, Object?> extensions;

  MindMapNode get root => nodes[rootId]!;
  int get nodeCount => nodes.length;

  MindMapNode? node(String id) => nodes[id];
  bool contains(String id) => nodes.containsKey(id);

  late final Map<String, List<MindMapNode>> _children = _indexChildren();

  Map<String, List<MindMapNode>> _indexChildren() {
    final out = <String, List<MindMapNode>>{};
    for (final n in nodes.values) {
      final p = n.parentId;
      if (p != null) (out[p] ??= []).add(n);
    }
    for (final list in out.values) {
      list.sort((a, b) => compareByOrder(a.orderKey, a.id, b.orderKey, b.id));
    }
    return {for (final e in out.entries) e.key: List.unmodifiable(e.value)};
  }

  /// The children of [id] in order (by order key, then id).
  List<MindMapNode> childrenOf(String id) => _children[id] ?? const [];
  bool hasChildren(String id) => _children.containsKey(id);

  MindMapNode? parentOf(String id) {
    final p = nodes[id]?.parentId;
    return p == null ? null : nodes[p];
  }

  /// From the parent up to the root. Stops on a loop (only reachable in a
  /// map that failed validation).
  List<MindMapNode> ancestorsOf(String id) {
    final out = <MindMapNode>[];
    final seen = <String>{id};
    var p = nodes[id]?.parentId;
    while (p != null && seen.add(p)) {
      final n = nodes[p];
      if (n == null) break;
      out.add(n);
      p = n.parentId;
    }
    return out;
  }

  /// Whether [ancestorId] is [id] itself or above it.
  bool isSelfOrAncestor(String ancestorId, String id) =>
      ancestorId == id || ancestorsOf(id).any((n) => n.id == ancestorId);

  late final Map<String, int> _depth = _indexDepth();

  Map<String, int> _indexDepth() {
    final out = <String, int>{rootId: 0};
    for (final n in preorder(rootId)) {
      if (n.id != rootId) out[n.id] = out[n.parentId]! + 1;
    }
    return out;
  }

  /// Levels below the root (the root is 0); null for a node not under it.
  int? depthOf(String id) => _depth[id];

  int get maxDepth => _depth.values.fold(0, (a, b) => a > b ? a : b);

  /// [fromId] and everything under it, parents before children, siblings in
  /// order. Iterative, so a deep map cannot overflow the stack.
  Iterable<MindMapNode> preorder([String? fromId]) sync* {
    final start = nodes[fromId ?? rootId];
    if (start == null) return;
    final stack = <MindMapNode>[start];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      if (!seen.add(n.id)) continue;
      yield n;
      final kids = childrenOf(n.id);
      for (var i = kids.length - 1; i >= 0; i--) {
        stack.add(kids[i]);
      }
    }
  }

  /// The ids of [id] and all its descendants.
  Set<String> subtreeIds(String id) => {for (final n in preorder(id)) n.id};

  /// The index of the first-level branch [id] belongs to (for branch
  /// colours); null for the root.
  int? branchIndexOf(String id) {
    if (id == rootId) return null;
    final chain = [nodes[id]!, ...ancestorsOf(id)];
    final top = chain.length >= 2 ? chain[chain.length - 2] : chain.first;
    final i = childrenOf(rootId).indexWhere((n) => n.id == top.id);
    return i < 0 ? null : i;
  }

  /// Relationships with [nodeId] at either end, by id.
  List<MindMapRelationship> relationshipsOf(String nodeId) =>
      [for (final r in relationships.values) if (r.touches(nodeId)) r]..sort((a, b) => a.id.compareTo(b.id));

  MindMap copyWith({
    String? title,
    String? description,
    Map<String, MindMapNode>? nodes,
    Map<String, MindMapRelationship>? relationships,
    LayoutConfiguration? layout,
    MindMapTheme? theme,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, Object?>? extensions,
  }) =>
      MindMap(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        rootId: rootId,
        nodes: nodes ?? this.nodes,
        relationships: relationships ?? this.relationships,
        layout: layout ?? this.layout,
        theme: theme ?? this.theme,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        extensions: extensions ?? this.extensions,
      );
}
