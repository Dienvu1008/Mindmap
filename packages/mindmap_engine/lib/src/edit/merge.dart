import '../model/mind_map.dart';
import '../model/node.dart';
import '../model/order_key.dart';
import '../model/reference.dart';
import '../model/relationship.dart';
import '../model/validation.dart';
import 'diff.dart';
import 'edit.dart';

/// Which side wins where both changed the same thing. A host picks it by a
/// rule every device computes the same way (LifeFlow: the newer change),
/// so two devices merging the same pair reach the same map.
enum MergeSide { a, b }

enum MergeConflictKind {
  /// Both changed the same field of a node differently; [preferred] kept.
  nodeField,

  /// One side deleted a node the other changed: the changed node is kept.
  editedDeleted,

  /// Both changed one relationship differently; [preferred] kept.
  relationship,

  /// One side deleted a relationship the other changed: it is kept.
  relationshipEditedDeleted,

  /// Both changed a map property (title, description, layout, theme).
  property,

  /// A kept node's parent was gone; it was put under its nearest kept
  /// ancestor.
  reparented,

  /// Two moves closed a loop; one node went back to its earlier parent (or
  /// the root).
  cycleBroken,

  /// A relationship lost an end (its node was deleted); the relationship
  /// is reported here, not kept in the map.
  relationshipDropped,
}

/// Something the merge decided that a person may want to look at. The
/// value not kept is in [other], so nothing is lost: a host shows it as a
/// change to review (and both whole versions stay in its revisions).
final class MergeConflict {
  const MergeConflict(this.kind, {this.nodeId, this.relationshipId, this.field, this.other});
  final MergeConflictKind kind;
  final String? nodeId;
  final String? relationshipId;

  /// For field conflicts: `text`, `notes`, `style`, `position`, `title`...
  final String? field;

  /// The value that was not kept (a node, a relationship, a string...).
  final Object? other;
  @override
  String toString() => 'MergeConflict(${kind.name}${nodeId == null ? '' : ' node $nodeId'}${field == null ? '' : ' $field'})';
}

final class MergeResult {
  const MergeResult(this.map, this.conflicts);
  final MindMap map;
  final List<MergeConflict> conflicts;
  bool get isClean => conflicts.isEmpty;
}

/// Merges two values [a] and [b] of one map that both came from [base].
///
/// Per node (by id): a node changed on one side only takes that change; a
/// node changed on both sides is merged field by field (text, notes, style,
/// position, tags, references and metadata as sets keyed by their names);
/// a field changed differently on both sides takes the [prefer] side and
/// reports the other value. A node deleted on one side and changed on the
/// other is kept. Then the tree is repaired the same way on every device:
/// orphans go under their nearest kept ancestor, loops made by two moves
/// are broken at their smallest id. The result is always a valid map.
MergeResult mergeMindMaps(MindMap base, MindMap a, MindMap b, {required MergeSide prefer, MindMapLimits limits = MindMapLimits.standard}) {
  if (a.id != b.id || a.rootId != b.rootId || base.id != a.id || base.rootId != a.rootId) {
    throw ArgumentError('the three maps are not values of one map');
  }
  final conflicts = <MergeConflict>[];
  final preferA = prefer == MergeSide.a;
  T pick<T>(T x, T y) => preferA ? x : y;

  // ---- nodes ----
  final nodes = <String, MindMapNode>{};
  final ids = {...base.nodes.keys, ...a.nodes.keys, ...b.nodes.keys}.toList()..sort();
  for (final id in ids) {
    final o = base.nodes[id], x = a.nodes[id], y = b.nodes[id];
    MindMapNode? out;
    if (x == y) {
      out = x;
    } else if (x == o) {
      out = y;
    } else if (y == o) {
      out = x;
    } else if (x == null || y == null) {
      out = x ?? y; // deleted on one side, changed on the other: keep it
      conflicts.add(MergeConflict(MergeConflictKind.editedDeleted, nodeId: id, other: null));
    } else {
      out = _mergeNode(o, x, y, preferA, conflicts);
    }
    if (out != null) nodes[id] = out;
  }

  // ---- relationships ----
  final rels = <String, MindMapRelationship>{};
  final rids = {...base.relationships.keys, ...a.relationships.keys, ...b.relationships.keys}.toList()..sort();
  for (final id in rids) {
    final o = base.relationships[id], x = a.relationships[id], y = b.relationships[id];
    MindMapRelationship? out;
    if (x == y) {
      out = x;
    } else if (x == o) {
      out = y;
    } else if (y == o) {
      out = x;
    } else if (x == null || y == null) {
      out = x ?? y;
      conflicts.add(MergeConflict(MergeConflictKind.relationshipEditedDeleted, relationshipId: id));
    } else {
      out = pick(x, y);
      conflicts.add(MergeConflict(MergeConflictKind.relationship, relationshipId: id, other: preferA ? y : x));
    }
    if (out != null) rels[id] = out;
  }

  // ---- properties ----
  V prop<V>(String field, V o, V x, V y) {
    if (x == y || y == o) return x;
    if (x == o) return y;
    conflicts.add(MergeConflict(MergeConflictKind.property, field: field, other: preferA ? y : x));
    return pick(x, y);
  }

  final title = prop('title', base.title, a.title, b.title);
  final description = prop('description', base.description, a.description, b.description);
  final layout = prop('layout', base.layout, a.layout, b.layout);
  final theme = prop('theme', base.theme, a.theme, b.theme);

  // ---- repair: the root, orphans, loops ----
  final rootId = base.rootId;
  nodes[rootId] ??= (pick(a.nodes[rootId], b.nodes[rootId]) ?? base.nodes[rootId])!;
  if (nodes[rootId]!.parentId != null) nodes[rootId] = nodes[rootId]!.copyWith(toRoot: true);

  // A kept node whose parent is gone goes under its nearest kept ancestor
  // in the sides' trees (the preferred side first), else the root.
  String? keptAncestor(String id) {
    for (final m in preferA ? [a, b, base] : [b, a, base]) {
      for (final anc in m.ancestorsOf(id)) {
        if (nodes.containsKey(anc.id)) return anc.id;
      }
    }
    return null;
  }

  for (final id in nodes.keys.toList()..sort()) {
    final n = nodes[id]!;
    if (id == rootId) continue;
    if (n.parentId == null || !nodes.containsKey(n.parentId)) {
      final p = keptAncestor(id) ?? rootId;
      nodes[id] = n.copyWith(parentId: p == id ? rootId : p);
      conflicts.add(MergeConflict(MergeConflictKind.reparented, nodeId: id));
    }
  }

  // Loops: any node not reached from the root is in (or under) a loop.
  // Break each at its smallest id: back to its base parent when that ends
  // the loop, else to the root. Repeat until all are reached.
  for (var guard = 0; guard <= nodes.length; guard++) {
    final reached = _reach(nodes, rootId);
    if (reached.length == nodes.length) break;
    final stray = (nodes.keys.where((id) => !reached.contains(id)).toList()..sort());
    // A node of the loop: follow parents until one repeats.
    final seen = <String>{};
    var at = stray.first;
    while (seen.add(at)) {
      at = nodes[at]!.parentId!;
    }
    final loop = <String>[at];
    for (var p = nodes[at]!.parentId!; p != at; p = nodes[p]!.parentId!) {
      loop.add(p);
    }
    loop.sort();
    final pickId = loop.first;
    final baseParent = base.nodes[pickId]?.parentId;
    final candidate = baseParent != null && reached.contains(baseParent) ? baseParent : rootId;
    final siblings = [for (final n in nodes.values) if (n.parentId == candidate) n.orderKey]..sort();
    nodes[pickId] = nodes[pickId]!.copyWith(parentId: candidate, orderKey: orderKeyBetween(siblings.isEmpty ? null : siblings.last, null));
    conflicts.add(MergeConflict(MergeConflictKind.cycleBroken, nodeId: pickId));
  }

  for (final id in rels.keys.toList()) {
    final r = rels[id]!;
    if (!nodes.containsKey(r.sourceId) || !nodes.containsKey(r.targetId)) {
      rels.remove(id);
      conflicts.add(MergeConflict(MergeConflictKind.relationshipDropped, relationshipId: id, other: r));
    }
  }

  final merged = MindMap(
    id: base.id,
    title: title,
    description: description,
    rootId: rootId,
    nodes: nodes,
    relationships: rels,
    layout: layout,
    theme: theme,
    createdAt: base.createdAt ?? a.createdAt ?? b.createdAt,
    updatedAt: _later(a.updatedAt, b.updatedAt),
    extensions: _mergeExtensions(base.extensions, a.extensions, b.extensions, preferA),
  );
  final issues = validateMindMap(merged, limits: limits);
  if (issues.isNotEmpty) {
    // Only a limit can still fail (two sides that each added many nodes).
    throw InvalidMindMapException(issues);
  }
  return MergeResult(merged, conflicts);
}

DateTime? _later(DateTime? x, DateTime? y) => x == null ? y : (y == null || x.isAfter(y) ? x : y);

Set<String> _reach(Map<String, MindMapNode> nodes, String rootId) {
  final kids = <String, List<String>>{};
  for (final n in nodes.values) {
    if (n.parentId != null) (kids[n.parentId!] ??= []).add(n.id);
  }
  final out = <String>{};
  final stack = [rootId];
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    if (out.add(id)) stack.addAll(kids[id] ?? const []);
  }
  return out;
}

MindMapNode _mergeNode(MindMapNode? o, MindMapNode x, MindMapNode y, bool preferA, List<MergeConflict> conflicts) {
  // Both created the same id from nothing: only possible with forged or
  // reused ids; treat the absent base as empty fields.
  final base = o ?? MindMapNode(id: x.id, parentId: x.parentId, orderKey: x.orderKey);
  V field<V>(String name, V b, V vx, V vy) {
    if (vx == vy || vy == b) return vx;
    if (vx == b) return vy;
    conflicts.add(MergeConflict(MergeConflictKind.nodeField, nodeId: x.id, field: name, other: preferA ? vy : vx));
    return preferA ? vx : vy;
  }

  final text = field('text', base.text, x.text, y.text);
  final notes = field('notes', base.notes, x.notes, y.notes);
  final style = field('style', base.style, x.style, y.style);
  final pos = field('position', (base.parentId, base.orderKey), (x.parentId, x.orderKey), (y.parentId, y.orderKey));
  final tags = _mergeSet(base.tags.toSet(), x.tags.toSet(), y.tags.toSet()).toList()..sort();
  final refs = _mergeKeyed<ResourceReference>(
    {for (final r in base.references) r.key: r},
    {for (final r in x.references) r.key: r},
    {for (final r in y.references) r.key: r},
    preferA,
    (k, other) => conflicts.add(MergeConflict(MergeConflictKind.nodeField, nodeId: x.id, field: 'reference:$k', other: other)),
  );
  // The preferred side's order, then the other side's, then the rest:
  // the same whichever device merges.
  final first = preferA ? x : y, second = preferA ? y : x;
  final order = [...first.references.map((r) => r.key), ...second.references.map((r) => r.key), ...refs.keys];
  final seen = <String>{};
  final refList = [for (final k in order) if (refs.containsKey(k) && seen.add(k)) refs[k]!];
  final meta = _mergeKeyed<String>(base.metadata, x.metadata, y.metadata, preferA,
      (k, other) => conflicts.add(MergeConflict(MergeConflictKind.nodeField, nodeId: x.id, field: 'metadata:$k', other: other)));
  return MindMapNode(
    id: x.id,
    parentId: pos.$1,
    orderKey: pos.$2,
    text: text,
    notes: notes,
    style: style,
    tags: tags,
    references: refList,
    metadata: Map.fromEntries(meta.entries.toList()..sort((p, q) => p.key.compareTo(q.key))),
  );
}

/// Added on either side stays added, removed on either side stays removed.
Set<T> _mergeSet<T>(Set<T> o, Set<T> x, Set<T> y) => {
      ...o.where((e) => x.contains(e) && y.contains(e)),
      ...x.difference(o),
      ...y.difference(o),
    };

Map<String, V> _mergeKeyed<V>(Map<String, V> o, Map<String, V> x, Map<String, V> y, bool preferA, void Function(String key, V? other) conflict) {
  final out = <String, V>{};
  for (final k in ({...o.keys, ...x.keys, ...y.keys}.toList()..sort())) {
    final b = o[k], vx = x[k], vy = y[k];
    V? v;
    if (vx == vy || vy == b) {
      v = vx;
    } else if (vx == b) {
      v = vy;
    } else if (vx == null || vy == null) {
      v = vx ?? vy; // removed on one side, changed on the other: keep it
    } else {
      conflict(k, preferA ? vy : vx);
      v = preferA ? vx : vy;
    }
    if (v != null) out[k] = v;
  }
  return out;
}

Map<String, Object?> _mergeExtensions(Map<String, Object?> o, Map<String, Object?> x, Map<String, Object?> y, bool preferA) {
  // Host data: by top-level key, the changed side; both changed: preferred.
  final out = <String, Object?>{};
  for (final k in {...o.keys, ...x.keys, ...y.keys}) {
    final b = o[k], vx = x[k], vy = y[k];
    final hx = x.containsKey(k), hy = y.containsKey(k);
    if (_jsonEq(vx, b) && hx == o.containsKey(k)) {
      if (hy) out[k] = vy;
    } else if (_jsonEq(vy, b) && hy == o.containsKey(k)) {
      if (hx) out[k] = vx;
    } else {
      final keep = preferA ? (hx ? vx : vy) : (hy ? vy : vx);
      if (hx || hy) out[k] = keep;
    }
  }
  return out;
}

bool _jsonEq(Object? p, Object? q) {
  if (p is Map && q is Map) {
    if (p.length != q.length) return false;
    for (final k in p.keys) {
      if (!q.containsKey(k) || !_jsonEq(p[k], q[k])) return false;
    }
    return true;
  }
  if (p is List && q is List) {
    if (p.length != q.length) return false;
    for (var i = 0; i < p.length; i++) {
      if (!_jsonEq(p[i], q[i])) return false;
    }
    return true;
  }
  return p == q;
}

/// The merge as an edit on [a] (what a device applies to its own copy).
Edit mergeEdit(MindMap a, MergeResult r) => diffMaps(a, r.map, label: 'merge');
