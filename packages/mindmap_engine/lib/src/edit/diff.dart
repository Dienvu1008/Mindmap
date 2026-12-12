import '../model/mind_map.dart';
import 'edit.dart';

/// The edit that turns [from] into [to] (two values of the same map, for
/// example two revisions). Applying it to [from] gives a map equal in
/// content to [to]. Nodes and relationships are compared by id.
Edit diffMaps(MindMap from, MindMap to, {String label = 'diff'}) {
  if (from.id != to.id || from.rootId != to.rootId) {
    throw ArgumentError('the maps are not two values of one map (different id or root)');
  }
  final changes = <MapChange>[];
  final relIds = {...from.relationships.keys, ...to.relationships.keys}.toList()..sort();
  // Removals of relationships first, as EditBuilder orders them.
  for (final id in relIds) {
    final a = from.relationships[id], b = to.relationships[id];
    if (a != null && b == null) changes.add(RelationshipChange(a, null));
  }
  final nodeIds = {...from.nodes.keys, ...to.nodes.keys}.toList()..sort();
  for (final id in nodeIds) {
    final a = from.nodes[id], b = to.nodes[id];
    if (a != b) changes.add(NodeChange(a, b));
  }
  for (final id in relIds) {
    final a = from.relationships[id], b = to.relationships[id];
    if (b != null && a != b) changes.add(RelationshipChange(a, b));
  }
  final pa = MapProperties.of(from), pb = MapProperties.of(to);
  if (pa != pb) changes.add(PropertiesChange(pa, pb));
  return Edit(label: label, changes: changes);
}

/// Counts of what an edit does, for a preview or a revision list.
final class EditSummary {
  const EditSummary({
    this.nodesAdded = 0,
    this.nodesRemoved = 0,
    this.nodesMoved = 0,
    this.nodesChanged = 0,
    this.relationshipsAdded = 0,
    this.relationshipsRemoved = 0,
    this.relationshipsChanged = 0,
    this.propertiesChanged = false,
  });

  factory EditSummary.of(Edit e) {
    var na = 0, nr = 0, nm = 0, nc = 0, ra = 0, rr = 0, rc = 0;
    var p = false;
    for (final c in e.changes) {
      switch (c) {
        case NodeChange(:final before, :final after):
          if (before == null) {
            na++;
          } else if (after == null) {
            nr++;
          } else {
            final moved = before.parentId != after.parentId || before.orderKey != after.orderKey;
            final changed = before.text != after.text ||
                before.notes != after.notes ||
                before.style != after.style ||
                before.tags.join('\n') != after.tags.join('\n') ||
                before.references.length != after.references.length ||
                !before.references.every(after.references.contains) ||
                before.metadata.length != after.metadata.length ||
                before.metadata.entries.any((x) => after.metadata[x.key] != x.value);
            if (moved) nm++;
            if (changed) nc++;
          }
        case RelationshipChange(:final before, :final after):
          if (before == null) {
            ra++;
          } else if (after == null) {
            rr++;
          } else {
            rc++;
          }
        case PropertiesChange():
          p = true;
      }
    }
    return EditSummary(
      nodesAdded: na,
      nodesRemoved: nr,
      nodesMoved: nm,
      nodesChanged: nc,
      relationshipsAdded: ra,
      relationshipsRemoved: rr,
      relationshipsChanged: rc,
      propertiesChanged: p,
    );
  }

  final int nodesAdded;
  final int nodesRemoved;
  final int nodesMoved;
  final int nodesChanged;
  final int relationshipsAdded;
  final int relationshipsRemoved;
  final int relationshipsChanged;
  final bool propertiesChanged;

  bool get isEmpty =>
      nodesAdded + nodesRemoved + nodesMoved + nodesChanged + relationshipsAdded + relationshipsRemoved + relationshipsChanged == 0 &&
      !propertiesChanged;

  /// Removes something the person wrote (nodes or links).
  bool get isDestructive => nodesRemoved > 0 || relationshipsRemoved > 0;
}
