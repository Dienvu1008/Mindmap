import '../model/ids.dart';
import '../model/layout_config.dart';
import '../model/mind_map.dart';
import '../model/node.dart';
import '../model/order_key.dart';
import '../model/relationship.dart';
import '../model/theme.dart';
import '../model/validation.dart';

/// The map-level properties an edit can change.
final class MapProperties {
  const MapProperties({required this.title, required this.description, required this.layout, required this.theme});
  factory MapProperties.of(MindMap m) =>
      MapProperties(title: m.title, description: m.description, layout: m.layout, theme: m.theme);

  final String title;
  final String description;
  final LayoutConfiguration layout;
  final MindMapTheme theme;

  @override
  bool operator ==(Object other) =>
      other is MapProperties &&
      other.title == title &&
      other.description == description &&
      other.layout == layout &&
      other.theme == theme;
  @override
  int get hashCode => Object.hash(title, description, layout, theme);
}

/// One item before and after. A null [before] is a creation, a null
/// [after] a removal.
sealed class MapChange {
  const MapChange();
  MapChange get inverse;
}

final class NodeChange extends MapChange {
  const NodeChange(this.before, this.after) : assert(before != null || after != null);
  final MindMapNode? before;
  final MindMapNode? after;
  String get id => (after ?? before)!.id;
  @override
  NodeChange get inverse => NodeChange(after, before);
}

final class RelationshipChange extends MapChange {
  const RelationshipChange(this.before, this.after) : assert(before != null || after != null);
  final MindMapRelationship? before;
  final MindMapRelationship? after;
  String get id => (after ?? before)!.id;
  @override
  RelationshipChange get inverse => RelationshipChange(after, before);
}

final class PropertiesChange extends MapChange {
  const PropertiesChange(this.before, this.after);
  final MapProperties before;
  final MapProperties after;
  @override
  PropertiesChange get inverse => PropertiesChange(after, before);
}

/// A change of a map that can be applied, undone (its [inverse]) and
/// recorded. [label] names the command that made it (`addChild`, `move`,
/// ...), for undo menus and audit. [focus] are the nodes a UI should select
/// after applying it; [focusOnUndo] after applying its inverse.
final class Edit {
  Edit({
    required this.label,
    required List<MapChange> changes,
    List<String> focus = const [],
    List<String> focusOnUndo = const [],
  })  : changes = List.unmodifiable(changes),
        focus = List.unmodifiable(focus),
        focusOnUndo = List.unmodifiable(focusOnUndo);

  final String label;
  final List<MapChange> changes;
  final List<String> focus;
  final List<String> focusOnUndo;

  bool get isEmpty => changes.isEmpty;

  Edit get inverse => Edit(
        label: label,
        changes: [for (final c in changes.reversed) c.inverse],
        focus: focusOnUndo,
        focusOnUndo: focus,
      );

  /// The ids of the nodes this edit creates, changes or removes.
  Set<String> get touchedNodeIds => {for (final c in changes) if (c is NodeChange) c.id};
}

/// Why a command was refused. [code] is stable; [message] is English.
final class EditRejected implements Exception {
  const EditRejected(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'EditRejected($code: $message)';
}

/// The map no longer holds what an edit expected (it was computed against
/// another version). Nothing is applied.
final class EditConflict implements Exception {
  const EditConflict(this.message);
  final String message;
  @override
  String toString() => 'EditConflict($message)';
}

/// Applies [edit] to [map].
///
/// Every change's `before` must equal what [map] holds now, otherwise
/// [EditConflict] is thrown and nothing changes. The result is checked for
/// the tree rules around the changed nodes (parents exist, no cycle, no
/// orphan, relationships point to nodes); a full [validateMindMap] runs
/// with [fullCheck]. A broken result throws [InvalidMindMapException].
MindMap applyEdit(MindMap map, Edit edit, {bool fullCheck = false, MindMapLimits limits = MindMapLimits.standard, DateTime? now}) {
  if (edit.isEmpty) return map;
  final nodes = Map.of(map.nodes);
  final rels = Map.of(map.relationships);
  var props = MapProperties.of(map);
  for (final c in edit.changes) {
    switch (c) {
      case NodeChange(:final before, :final after):
        final id = c.id;
        if (nodes[id] != before) throw EditConflict('node $id changed since the edit was made');
        if (after == null) {
          nodes.remove(id);
        } else {
          nodes[id] = after;
        }
      case RelationshipChange(:final before, :final after):
        final id = c.id;
        if (rels[id] != before) throw EditConflict('relationship $id changed since the edit was made');
        if (after == null) {
          rels.remove(id);
        } else {
          rels[id] = after;
        }
      case PropertiesChange(:final before, :final after):
        if (props != before) throw const EditConflict('the map properties changed since the edit was made');
        props = after;
    }
  }
  final next = MindMap(
    id: map.id,
    title: props.title,
    description: props.description,
    rootId: map.rootId,
    nodes: nodes,
    relationships: rels,
    layout: props.layout,
    theme: props.theme,
    createdAt: map.createdAt,
    updatedAt: now?.toUtc() ?? map.updatedAt,
    extensions: map.extensions,
  );
  final issues = fullCheck ? validateMindMap(next, limits: limits) : _localIssues(next, edit, limits);
  if (issues.isNotEmpty) throw InvalidMindMapException(issues);
  return next;
}

/// The rules an edit can break, checked only around what it touched.
List<MindMapIssue> _localIssues(MindMap m, Edit edit, MindMapLimits limits) {
  final out = <MindMapIssue>[];
  if (m.nodes.length > limits.maxNodes) out.add(MindMapIssue('map.nodes', 'a map has at most ${limits.maxNodes} nodes'));
  if (m.relationships.length > limits.maxRelationships) {
    out.add(MindMapIssue('map.relationships', 'a map has at most ${limits.maxRelationships} relationships'));
  }
  if (!m.nodes.containsKey(m.rootId)) return [...out, const MindMapIssue('root.missing', 'the root node is missing')];
  final removed = <String>{};
  for (final c in edit.changes) {
    switch (c) {
      case NodeChange(:final after):
        if (after == null) {
          removed.add(c.id);
          continue;
        }
        final n = after;
        if (!isValidId(n.id)) out.add(MindMapIssue('node.id', 'a node id is not valid', nodeId: n.id));
        if (!isValidOrderKey(n.orderKey)) out.add(MindMapIssue('node.orderKey', 'a node has a bad order key', nodeId: n.id));
        if (n.id == m.rootId) {
          if (n.parentId != null) out.add(MindMapIssue('root.parent', 'the root has a parent', nodeId: n.id));
          continue;
        }
        if (n.parentId == null) {
          out.add(MindMapIssue('node.secondRoot', 'a node other than the root has no parent', nodeId: n.id));
          continue;
        }
        if (n.text.length > limits.maxTextLength) out.add(MindMapIssue('node.text', 'a node text is too long', nodeId: n.id));
        if (n.notes.length > limits.maxNotesLength) out.add(MindMapIssue('node.notes', 'node notes are too long', nodeId: n.id));
        // Walk up: every ancestor exists and the root is reached.
        final seen = <String>{n.id};
        String? p = n.parentId;
        var depth = 0;
        while (p != null) {
          if (!seen.add(p)) {
            out.add(MindMapIssue('node.cycle', 'a node would be its own ancestor', nodeId: n.id));
            break;
          }
          final pn = m.nodes[p];
          if (pn == null) {
            out.add(MindMapIssue('node.parent', 'a node\'s parent is missing', nodeId: n.id));
            break;
          }
          depth++;
          p = pn.parentId;
        }
        if (depth > limits.maxDepth) out.add(MindMapIssue('map.depth', 'a map is at most ${limits.maxDepth} levels deep', nodeId: n.id));
      case RelationshipChange(:final after):
        if (after == null) continue;
        if (!isValidId(after.id)) out.add(MindMapIssue('rel.id', 'a relationship id is not valid', relationshipId: after.id));
        if (!m.nodes.containsKey(after.sourceId) || !m.nodes.containsKey(after.targetId)) {
          out.add(MindMapIssue('rel.endpoint', 'a relationship points to a missing node', relationshipId: after.id));
        }
        if (after.sourceId == after.targetId) {
          out.add(MindMapIssue('rel.self', 'a relationship joins a node to itself', relationshipId: after.id));
        }
        if (!isValidRelationshipType(after.type)) {
          out.add(MindMapIssue('rel.type', 'a relationship type is not valid', relationshipId: after.id));
        }
      case PropertiesChange(:final after):
        final t = after.title.trim();
        if (t.isEmpty || after.title.length > limits.maxTitleLength) {
          out.add(MindMapIssue('map.title', 'a title is 1 to ${limits.maxTitleLength} characters'));
        }
        if (after.layout.validate() case final why?) out.add(MindMapIssue('map.layout', why));
        if (after.theme.validate() case final why?) out.add(MindMapIssue('map.theme', why));
    }
  }
  if (removed.isNotEmpty) {
    // Nothing may still hang under or point to a removed node.
    for (final n in m.nodes.values) {
      if (removed.contains(n.parentId)) {
        out.add(MindMapIssue('node.parent', 'a node\'s parent was removed', nodeId: n.id));
      }
    }
    for (final r in m.relationships.values) {
      if (removed.contains(r.sourceId) || removed.contains(r.targetId)) {
        out.add(MindMapIssue('rel.endpoint', 'a relationship points to a removed node', relationshipId: r.id));
      }
    }
  }
  return out;
}

/// Collects changes against a working copy of a map. Several puts of one
/// item keep its first `before` and its last `after`; an item put back as
/// it was leaves no change.
final class EditBuilder {
  EditBuilder(this.base)
      : _nodes = Map.of(base.nodes),
        _rels = Map.of(base.relationships),
        _props = MapProperties.of(base);

  final MindMap base;
  final Map<String, MindMapNode> _nodes;
  final Map<String, MindMapRelationship> _rels;
  MapProperties _props;
  // Insertion-ordered sets: the order items were first touched.
  final _nodeOrder = <String>{};
  final _relOrder = <String>{};

  MindMapNode? node(String id) => _nodes[id];
  MindMapRelationship? relationship(String id) => _rels[id];
  Iterable<MindMapNode> get nodes => _nodes.values;
  Iterable<MindMapRelationship> get relationships => _rels.values;
  MapProperties get properties => _props;

  /// The children of [id] in the working copy, in order. O(n).
  List<MindMapNode> childrenOf(String id) =>
      [for (final n in _nodes.values) if (n.parentId == id) n]..sort((a, b) => compareByOrder(a.orderKey, a.id, b.orderKey, b.id));

  void putNode(MindMapNode n) {
    _nodeOrder.add(n.id);
    _nodes[n.id] = n;
  }

  void removeNode(String id) {
    _nodeOrder.add(id);
    _nodes.remove(id);
  }

  void putRelationship(MindMapRelationship r) {
    _relOrder.add(r.id);
    _rels[r.id] = r;
  }

  void removeRelationship(String id) {
    _relOrder.add(id);
    _rels.remove(id);
  }

  void setProperties(MapProperties p) => _props = p;

  /// The working copy as a map (O(n)); for commands that need indexes of
  /// the intermediate state.
  MindMap snapshot() => MindMap(
        id: base.id,
        title: _props.title,
        description: _props.description,
        rootId: base.rootId,
        nodes: _nodes,
        relationships: _rels,
        layout: _props.layout,
        theme: _props.theme,
        createdAt: base.createdAt,
        updatedAt: base.updatedAt,
        extensions: base.extensions,
      );

  /// Relationships first removed, then nodes removed (children before
  /// parents is not needed: all changes apply before the check), then
  /// node puts, then relationship puts: each in the order first touched.
  Edit build(String label, {List<String> focus = const [], List<String> focusOnUndo = const []}) {
    final changes = <MapChange>[];
    final relRemovals = <MapChange>[], relPuts = <MapChange>[];
    for (final id in _relOrder) {
      final b = base.relationships[id], a = _rels[id];
      if (b == a) continue;
      (a == null ? relRemovals : relPuts).add(RelationshipChange(b, a));
    }
    changes.addAll(relRemovals);
    for (final id in _nodeOrder) {
      final b = base.nodes[id], a = _nodes[id];
      if (b == a) continue;
      changes.add(NodeChange(b, a));
    }
    changes.addAll(relPuts);
    final before = MapProperties.of(base);
    if (_props != before) changes.add(PropertiesChange(before, _props));
    return Edit(label: label, changes: changes, focus: focus, focusOnUndo: focusOnUndo);
  }
}
