import '../model/mind_map.dart';
import '../model/reference.dart';
import '../model/style.dart';

/// A subtree without ids or places: what is pasted, imported into a map,
/// made from a template or proposed by an assistant. Ids are given when it
/// is inserted. [key] is a local name that [BranchRelationshipSpec]s use to
/// point at nodes of the branch.
final class BranchSpec {
  BranchSpec({
    required this.text,
    this.key,
    this.notes = '',
    this.style = NodeStyle.empty,
    List<String> tags = const [],
    List<ResourceReference> references = const [],
    Map<String, String> metadata = const {},
    List<BranchSpec> children = const [],
  })  : tags = List.unmodifiable(tags),
        references = List.unmodifiable(references),
        metadata = Map.unmodifiable(metadata),
        children = List.unmodifiable(children);

  final String text;
  final String? key;
  final String notes;
  final NodeStyle style;
  final List<String> tags;
  final List<ResourceReference> references;
  final Map<String, String> metadata;
  final List<BranchSpec> children;

  /// Nodes in this branch, itself included.
  int get size {
    var n = 0;
    final stack = <BranchSpec>[this];
    while (stack.isNotEmpty) {
      final s = stack.removeLast();
      n++;
      stack.addAll(s.children);
    }
    return n;
  }

  /// Levels in this branch (1 for a leaf).
  int get depth {
    var best = 0;
    final stack = <(BranchSpec, int)>[(this, 1)];
    while (stack.isNotEmpty) {
      final (s, d) = stack.removeLast();
      if (d > best) best = d;
      for (final c in s.children) {
        stack.add((c, d + 1));
      }
    }
    return best;
  }

  /// The branch at [nodeId] of [map], each node keyed by its id.
  factory BranchSpec.of(MindMap map, String nodeId) {
    BranchSpec build(String id) {
      final n = map.node(id)!;
      return BranchSpec(
        key: n.id,
        text: n.text,
        notes: n.notes,
        style: n.style,
        tags: n.tags,
        references: n.references,
        metadata: n.metadata,
        children: [for (final c in map.childrenOf(id)) build(c.id)],
      );
    }

    // Recursion depth is bounded by the map's depth limit.
    return build(nodeId);
  }
}

/// A relationship between nodes of a branch (by [BranchSpec.key]), or from
/// one of them to an existing node of the map (by its id).
final class BranchRelationshipSpec {
  const BranchRelationshipSpec({required this.sourceKey, required this.targetKey, this.type = 'related', this.label = ''});
  final String sourceKey;
  final String targetKey;
  final String type;
  final String label;
}

/// The relationships with both ends inside the branch at [nodeId], keyed by
/// node ids (as [BranchSpec.of] keys them).
List<BranchRelationshipSpec> relationshipsWithin(MindMap map, String nodeId) {
  final inside = map.subtreeIds(nodeId);
  return [
    for (final r in (map.relationships.values.toList()..sort((a, b) => a.id.compareTo(b.id))))
      if (inside.contains(r.sourceId) && inside.contains(r.targetId))
        BranchRelationshipSpec(sourceKey: r.sourceId, targetKey: r.targetId, type: r.type, label: r.label)
  ];
}
