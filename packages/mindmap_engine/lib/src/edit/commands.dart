import '../model/ids.dart';
import '../model/layout_config.dart';
import '../model/mind_map.dart';
import '../model/node.dart';
import '../model/order_key.dart';
import '../model/reference.dart';
import '../model/relationship.dart';
import '../model/style.dart';
import '../model/theme.dart';
import '../model/validation.dart';
import 'branch.dart';
import 'edit.dart';

/// What happens to the children of a deleted node.
enum DeleteMode {
  /// The node and everything under it go.
  subtree,

  /// Only the node goes; its children take its place under its parent.
  keepChildren,
}

/// The editing commands. Each returns an [Edit] to apply with `applyEdit`
/// (or through a session, for undo), or throws [EditRejected] with a stable
/// code when the command makes no sense for [map]. Commands never mutate
/// [map].
final class MindMapCommands {
  MindMapCommands({IdGenerator? ids, this.limits = MindMapLimits.standard}) : ids = ids ?? RandomIdGenerator();

  final IdGenerator ids;
  final MindMapLimits limits;

  MindMapNode _node(MindMap map, String id) =>
      map.node(id) ?? (throw EditRejected('node.missing', 'there is no node $id'));

  String _text(String text) {
    if (text.length > limits.maxTextLength) {
      throw EditRejected('node.text', 'a node text is at most ${limits.maxTextLength} characters');
    }
    return text;
  }

  /// The key for a node placed at [index] among [siblings] (the moved node
  /// already left out). Null [index] or past the end: last.
  static String keyAt(List<MindMapNode> siblings, int? index) {
    final i = index == null || index > siblings.length ? siblings.length : (index < 0 ? 0 : index);
    final before = i == 0 ? null : siblings[i - 1].orderKey;
    String? after;
    // Siblings may share a key (after two hosts merged); skip equal keys.
    for (var j = i; j < siblings.length; j++) {
      if (before == null || siblings[j].orderKey.compareTo(before) > 0) {
        after = siblings[j].orderKey;
        break;
      }
    }
    return orderKeyBetween(before, after);
  }

  // ---- adding -------------------------------------------------------------

  /// A new node under [parentId] at [index] (null: last).
  Edit addChild(MindMap map, String parentId, {String text = '', int? index, String? id}) {
    _node(map, parentId);
    final nid = id ?? ids.newId();
    if (map.contains(nid)) throw EditRejected('node.exists', 'a node $nid exists');
    final key = keyAt(map.childrenOf(parentId), index);
    final n = MindMapNode(id: nid, parentId: parentId, orderKey: key, text: _text(text));
    return Edit(label: 'addChild', changes: [NodeChange(null, n)], focus: [nid], focusOnUndo: [parentId]);
  }

  /// A new node right after (or before) [nodeId], under the same parent.
  Edit addSibling(MindMap map, String nodeId, {String text = '', bool before = false, String? id}) {
    final n = _node(map, nodeId);
    if (n.isRoot) throw const EditRejected('root.sibling', 'the root has no siblings');
    final siblings = map.childrenOf(n.parentId!);
    final i = siblings.indexWhere((s) => s.id == nodeId);
    return addChild(map, n.parentId!, text: text, index: before ? i : i + 1, id: id).relabel('addSibling', focusOnUndo: [nodeId]);
  }

  /// A whole branch under [parentId] at [index] (null: last), with new ids.
  /// Relationships in [branch] (by its local keys) are created too.
  Edit insertBranch(MindMap map, String parentId, BranchSpec branch, {int? index, String label = 'insertBranch'}) =>
      insertBranches(map, parentId, [branch], index: index, label: label);

  Edit insertBranches(MindMap map, String parentId, List<BranchSpec> branches,
      {int? index, String label = 'insertBranch', List<BranchRelationshipSpec> relationships = const []}) {
    _node(map, parentId);
    if (branches.isEmpty) throw const EditRejected('branch.empty', 'nothing to insert');
    final total = branches.fold(0, (s, b) => s + b.size);
    if (map.nodeCount + total > limits.maxNodes) {
      throw EditRejected('map.nodes', 'a map has at most ${limits.maxNodes} nodes');
    }
    final b = EditBuilder(map);
    final siblings = map.childrenOf(parentId);
    final i = index == null || index > siblings.length ? siblings.length : (index < 0 ? 0 : index);
    final lo = i == 0 ? null : siblings[i - 1].orderKey;
    final hi = i < siblings.length ? siblings[i].orderKey : null;
    final keys = (hi != null && lo != null && lo.compareTo(hi) >= 0)
        ? orderKeysAfter(lo, branches.length) // equal keys: append after them
        : orderKeysBetween(lo, hi, branches.length);
    final localIds = <String, String>{};
    final tops = <String>[];
    for (var k = 0; k < branches.length; k++) {
      tops.add(_putBranch(b, branches[k], parentId, keys[k], localIds));
    }
    for (final r in relationships) {
      final s = localIds[r.sourceKey] ?? (map.contains(r.sourceKey) ? r.sourceKey : null);
      final t = localIds[r.targetKey] ?? (map.contains(r.targetKey) ? r.targetKey : null);
      if (s == null || t == null || s == t) {
        throw EditRejected('rel.endpoint', 'a relationship of the branch points to an unknown node');
      }
      if (!isValidRelationshipType(r.type)) throw EditRejected('rel.type', 'the type "${r.type}" is not valid');
      b.putRelationship(MindMapRelationship(id: ids.newId(), sourceId: s, targetId: t, type: r.type, label: r.label));
    }
    return b.build(label, focus: tops, focusOnUndo: [parentId]);
  }

  String _putBranch(EditBuilder b, BranchSpec spec, String parentId, String key, Map<String, String> localIds) {
    final top = ids.newId();
    final stack = <(BranchSpec, String, String, String)>[(spec, top, parentId, key)];
    while (stack.isNotEmpty) {
      final (s, id, parent, k) = stack.removeLast();
      if (b.node(id) != null) throw EditRejected('node.exists', 'a node $id exists');
      if (s.key != null) localIds[s.key!] = id;
      b.putNode(MindMapNode(
        id: id,
        parentId: parent,
        orderKey: k,
        text: _text(s.text),
        notes: s.notes,
        style: s.style,
        tags: s.tags,
        references: s.references,
        metadata: s.metadata,
      ));
      final keys = orderKeysBetween(null, null, s.children.length);
      for (var i = s.children.length - 1; i >= 0; i--) {
        stack.add((s.children[i], ids.newId(), id, keys[i]));
      }
    }
    return top;
  }

  // ---- changing a node ----------------------------------------------------

  Edit _replace(MindMap map, String label, Iterable<String> nodeIds, MindMapNode Function(MindMapNode) change) {
    final b = EditBuilder(map);
    final list = nodeIds.toList();
    for (final id in list) {
      b.putNode(change(_node(map, id)));
    }
    return b.build(label, focus: list, focusOnUndo: list);
  }

  Edit setText(MindMap map, String nodeId, String text) =>
      _replace(map, 'setText', [nodeId], (n) => n.copyWith(text: _text(text)));

  Edit setNotes(MindMap map, String nodeId, String notes) {
    if (notes.length > limits.maxNotesLength) throw const EditRejected('node.notes', 'the notes are too long');
    return _replace(map, 'setNotes', [nodeId], (n) => n.copyWith(notes: notes));
  }

  /// Replaces the style of every node in [nodeIds] with [change] of it.
  Edit updateStyle(MindMap map, Iterable<String> nodeIds, NodeStyle Function(NodeStyle) change) =>
      _replace(map, 'setStyle', nodeIds, (n) {
        final s = change(n.style);
        if (s.validate() case final why?) throw EditRejected('node.style', why);
        return n.copyWith(style: s);
      });

  Edit setTags(MindMap map, String nodeId, Iterable<String> tags) {
    final t = normalizeTags(tags);
    if (t.length > limits.maxTagsPerNode || t.any((x) => x.length > limits.maxTagLength || x.contains('\n'))) {
      throw const EditRejected('node.tags', 'too many tags, or a tag that is too long');
    }
    return _replace(map, 'setTags', [nodeId], (n) => n.copyWith(tags: t));
  }

  Edit addTag(MindMap map, Iterable<String> nodeIds, String tag) {
    final t = tag.trim();
    if (t.isEmpty || t.length > limits.maxTagLength || t.contains('\n')) throw const EditRejected('node.tag', 'a tag is 1 to 64 characters');
    return _replace(map, 'addTag', nodeIds, (n) {
      if (n.tags.length >= limits.maxTagsPerNode && !n.tags.contains(t)) throw const EditRejected('node.tags', 'too many tags');
      return n.copyWith(tags: [...n.tags, t]);
    });
  }

  Edit removeTag(MindMap map, Iterable<String> nodeIds, String tag) =>
      _replace(map, 'removeTag', nodeIds, (n) => n.copyWith(tags: [for (final x in n.tags) if (x != tag) x]));

  /// Adds [ref] to the node, or updates its title when it is there.
  Edit addReference(MindMap map, String nodeId, ResourceReference ref) {
    if (ref.validate() case final why?) throw EditRejected('node.reference', why);
    return _replace(map, 'addReference', [nodeId], (n) {
      final i = n.references.indexWhere((r) => r.key == ref.key);
      if (i < 0 && n.references.length >= limits.maxReferencesPerNode) {
        throw const EditRejected('node.references', 'too many references');
      }
      final next = [...n.references];
      if (i < 0) {
        next.add(ref);
      } else {
        next[i] = ref;
      }
      return n.copyWith(references: next);
    });
  }

  Edit removeReference(MindMap map, String nodeId, String referenceKey) =>
      _replace(map, 'removeReference', [nodeId], (n) => n.copyWith(references: [for (final r in n.references) if (r.key != referenceKey) r]));

  /// Sets (or with a null [value], removes) one metadata entry.
  Edit setMetadata(MindMap map, String nodeId, String key, String? value) {
    if (!isValidId(key)) throw const EditRejected('node.metadata.entry', 'a metadata key is 1 to 64 id characters');
    if (value != null && value.length > limits.maxMetadataValueLength) {
      throw const EditRejected('node.metadata.entry', 'a metadata value is too long');
    }
    return _replace(map, 'setMetadata', [nodeId], (n) {
      final m = Map.of(n.metadata);
      if (value == null) {
        m.remove(key);
      } else {
        m[key] = value;
      }
      if (m.length > limits.maxMetadataEntries) throw const EditRejected('node.metadata', 'too many metadata entries');
      return n.copyWith(metadata: m);
    });
  }

  // ---- deleting -----------------------------------------------------------

  /// The ids of [nodeIds] without those under another one of them.
  static List<String> topmost(MindMap map, Iterable<String> nodeIds) {
    final set = nodeIds.toSet();
    return [
      for (final n in map.preorder())
        if (set.contains(n.id) && !map.ancestorsOf(n.id).any((a) => set.contains(a.id))) n.id
    ];
  }

  /// Deletes [nodeIds] (the root never). Relationships to any removed node
  /// are removed in the same edit, so undo brings them back.
  Edit delete(MindMap map, Iterable<String> nodeIds, {DeleteMode mode = DeleteMode.subtree}) {
    final asked = nodeIds.toList();
    if (asked.isEmpty) throw const EditRejected('delete.empty', 'nothing to delete');
    for (final id in asked) {
      if (_node(map, id).isRoot) throw const EditRejected('root.delete', 'the root cannot be deleted');
    }
    final b = EditBuilder(map);
    final removed = <String>{};
    // What to select after: the next sibling, else the previous, else the parent.
    final first = map.node(topmost(map, asked).first)!;
    final sibs = map.childrenOf(first.parentId!);
    final pos = sibs.indexWhere((s) => s.id == first.id);
    String? after;
    if (mode == DeleteMode.subtree) {
      for (final id in topmost(map, asked)) {
        for (final n in map.preorder(id)) {
          b.removeNode(n.id);
          removed.add(n.id);
        }
      }
      for (var k = pos + 1; k < sibs.length && after == null; k++) {
        if (!removed.contains(sibs[k].id)) after = sibs[k].id;
      }
      for (var k = pos - 1; k >= 0 && after == null; k--) {
        if (!removed.contains(sibs[k].id)) after = sibs[k].id;
      }
    } else {
      // Deepest first, so a child of a deleted child lands under a survivor.
      final order = [for (final n in map.preorder()) if (asked.contains(n.id)) n.id].reversed;
      for (final id in order) {
        final n = b.node(id)!;
        final siblings = b.childrenOf(n.parentId!);
        final i = siblings.indexWhere((s) => s.id == id);
        final lo = i == 0 ? null : siblings[i - 1].orderKey;
        final hi = i + 1 < siblings.length ? siblings[i + 1].orderKey : null;
        final kids = b.childrenOf(id);
        final keys = (lo != null && hi != null && lo.compareTo(hi) >= 0)
            ? orderKeysAfter(lo, kids.length)
            : orderKeysBetween(lo, hi, kids.length);
        for (var k = 0; k < kids.length; k++) {
          b.putNode(kids[k].copyWith(parentId: n.parentId, orderKey: keys[k]));
        }
        b.removeNode(id);
        removed.add(id);
        after ??= kids.isNotEmpty ? kids.first.id : null;
      }
    }
    for (final r in map.relationships.values) {
      if (removed.contains(r.sourceId) || removed.contains(r.targetId)) b.removeRelationship(r.id);
    }
    after ??= first.parentId;
    return b.build(mode == DeleteMode.subtree ? 'deleteSubtree' : 'deleteNode', focus: [after!], focusOnUndo: asked);
  }

  // ---- moving -------------------------------------------------------------

  /// Moves [nodeIds] (in tree order, those under another moved node go with
  /// it) under [parentId] at [index] of its children as they are without
  /// the moved nodes (null: last). Never under themselves.
  Edit move(MindMap map, Iterable<String> nodeIds, {required String parentId, int? index}) {
    _node(map, parentId);
    final moving = topmost(map, nodeIds);
    if (moving.isEmpty) throw const EditRejected('move.empty', 'nothing to move');
    for (final id in moving) {
      if (_node(map, id).isRoot) throw const EditRejected('root.move', 'the root cannot be moved');
      if (map.isSelfOrAncestor(id, parentId)) {
        throw const EditRejected('move.cycle', 'a node cannot move under itself or its descendants');
      }
    }
    final rest = [for (final c in map.childrenOf(parentId)) if (!moving.contains(c.id)) c];
    final i = index == null || index > rest.length ? rest.length : (index < 0 ? 0 : index);
    final lo = i == 0 ? null : rest[i - 1].orderKey;
    final hi = i < rest.length ? rest[i].orderKey : null;
    final keys = (lo != null && hi != null && lo.compareTo(hi) >= 0)
        ? orderKeysAfter(lo, moving.length)
        : orderKeysBetween(lo, hi, moving.length);
    final b = EditBuilder(map);
    for (var k = 0; k < moving.length; k++) {
      b.putNode(map.node(moving[k])!.copyWith(parentId: parentId, orderKey: keys[k]));
    }
    final e = b.build('move', focus: moving, focusOnUndo: moving);
    if (e.isEmpty) throw const EditRejected('move.none', 'the nodes are already there');
    return e;
  }

  /// One place up (negative [delta]) or down among its siblings.
  Edit reorder(MindMap map, String nodeId, int delta) {
    final n = _node(map, nodeId);
    if (n.isRoot) throw const EditRejected('root.move', 'the root cannot be moved');
    final sibs = map.childrenOf(n.parentId!);
    final i = sibs.indexWhere((s) => s.id == nodeId);
    final to = i + delta;
    if (delta == 0 || to < 0 || to >= sibs.length) throw const EditRejected('move.none', 'the node cannot move further');
    return move(map, [nodeId], parentId: n.parentId!, index: to).relabel('reorder');
  }

  /// One level up: right after its parent, under its grandparent.
  Edit promote(MindMap map, String nodeId) {
    final n = _node(map, nodeId);
    final p = n.isRoot ? null : map.node(n.parentId!)!;
    if (p == null || p.isRoot) throw const EditRejected('promote.top', 'the node is already at the first level');
    final sibs = map.childrenOf(p.parentId!);
    final i = sibs.indexWhere((s) => s.id == p.id);
    return move(map, [nodeId], parentId: p.parentId!, index: i + 1).relabel('promote');
  }

  /// One level down: last child of its previous sibling.
  Edit demote(MindMap map, String nodeId) {
    final n = _node(map, nodeId);
    if (n.isRoot) throw const EditRejected('root.move', 'the root cannot be moved');
    final sibs = map.childrenOf(n.parentId!);
    final i = sibs.indexWhere((s) => s.id == nodeId);
    if (i == 0) throw const EditRejected('demote.first', 'the first child has no sibling above to go under');
    return move(map, [nodeId], parentId: sibs[i - 1].id).relabel('demote');
  }

  // ---- duplicating --------------------------------------------------------

  /// A copy of each of [nodeIds] right after it, with new ids. With
  /// [withSubtree] the copies take the whole branch, and the relationships
  /// between nodes of the copied branch are copied too.
  Edit duplicate(MindMap map, Iterable<String> nodeIds, {bool withSubtree = true}) {
    final tops = topmost(map, nodeIds);
    if (tops.isEmpty) throw const EditRejected('duplicate.empty', 'nothing to duplicate');
    final copied = withSubtree ? tops.fold(0, (s, id) => s + map.subtreeIds(id).length) : tops.length;
    if (map.nodeCount + copied > limits.maxNodes) throw EditRejected('map.nodes', 'a map has at most ${limits.maxNodes} nodes');
    final b = EditBuilder(map);
    final focus = <String>[];
    final idMap = <String, String>{};
    for (final id in tops) {
      final n = _node(map, id);
      if (n.isRoot) throw const EditRejected('root.duplicate', 'the root cannot be duplicated');
      final sibs = b.childrenOf(n.parentId!);
      final i = sibs.indexWhere((s) => s.id == id);
      final key = keyAt(sibs, i + 1);
      final copyId = ids.newId();
      idMap[id] = copyId;
      b.putNode(n.cloneAs(id: copyId, parentId: n.parentId, orderKey: key));
      focus.add(copyId);
      if (!withSubtree) continue;
      for (final d in map.preorder(id).skip(1)) {
        final cid = ids.newId();
        idMap[d.id] = cid;
        b.putNode(d.cloneAs(id: cid, parentId: idMap[d.parentId]!, orderKey: d.orderKey));
      }
    }
    if (withSubtree) {
      for (final r in map.relationships.values) {
        final s = idMap[r.sourceId], t = idMap[r.targetId];
        if (s != null && t != null) {
          b.putRelationship(MindMapRelationship(id: ids.newId(), sourceId: s, targetId: t, type: r.type, label: r.label, style: r.style));
        }
      }
    }
    return b.build(withSubtree ? 'duplicateBranch' : 'duplicateNode', focus: focus, focusOnUndo: tops);
  }

  // ---- relationships ------------------------------------------------------

  Edit addRelationship(MindMap map, String sourceId, String targetId,
      {String type = 'related', String label = '', RelationshipStyle style = RelationshipStyle.empty, String? id}) {
    _node(map, sourceId);
    _node(map, targetId);
    if (sourceId == targetId) throw const EditRejected('rel.self', 'a node cannot be linked to itself');
    if (!isValidRelationshipType(type)) throw EditRejected('rel.type', 'the type "$type" is not valid');
    if (label.length > limits.maxLabelLength) throw const EditRejected('rel.label', 'the label is too long');
    if (map.relationships.values.any((r) => r.sourceId == sourceId && r.targetId == targetId && r.type == type)) {
      throw const EditRejected('rel.duplicate', 'these nodes are already linked this way');
    }
    if (map.relationships.length >= limits.maxRelationships) throw const EditRejected('map.relationships', 'too many relationships');
    final rid = id ?? ids.newId();
    if (map.relationships.containsKey(rid)) throw EditRejected('rel.exists', 'a relationship $rid exists');
    final r = MindMapRelationship(id: rid, sourceId: sourceId, targetId: targetId, type: type, label: label, style: style);
    return Edit(label: 'addRelationship', changes: [RelationshipChange(null, r)], focus: [sourceId], focusOnUndo: [sourceId]);
  }

  MindMapRelationship _rel(MindMap map, String id) =>
      map.relationships[id] ?? (throw EditRejected('rel.missing', 'there is no relationship $id'));

  Edit updateRelationship(MindMap map, String id, {String? type, String? label, RelationshipStyle? style, bool reverse = false}) {
    final r = _rel(map, id);
    if (type != null && !isValidRelationshipType(type)) throw EditRejected('rel.type', 'the type "$type" is not valid');
    if (label != null && label.length > limits.maxLabelLength) throw const EditRejected('rel.label', 'the label is too long');
    final next = r.copyWith(
      type: type,
      label: label,
      style: style,
      sourceId: reverse ? r.targetId : null,
      targetId: reverse ? r.sourceId : null,
    );
    if (next == r) throw const EditRejected('rel.none', 'nothing changed');
    return Edit(label: 'updateRelationship', changes: [RelationshipChange(r, next)]);
  }

  Edit removeRelationship(MindMap map, String id) {
    final r = _rel(map, id);
    return Edit(label: 'removeRelationship', changes: [RelationshipChange(r, null)], focus: [r.sourceId], focusOnUndo: [r.sourceId]);
  }

  // ---- the map ------------------------------------------------------------

  Edit _props(MindMap map, String label, MapProperties next) {
    final before = MapProperties.of(map);
    if (before == next) throw const EditRejected('map.none', 'nothing changed');
    return Edit(label: label, changes: [PropertiesChange(before, next)]);
  }

  Edit setTitle(MindMap map, String title) {
    final t = title.trim();
    if (t.isEmpty || t.length > limits.maxTitleLength) {
      throw EditRejected('map.title', 'a title is 1 to ${limits.maxTitleLength} characters');
    }
    final p = MapProperties.of(map);
    return _props(map, 'setTitle', MapProperties(title: t, description: p.description, layout: p.layout, theme: p.theme));
  }

  Edit setDescription(MindMap map, String description) {
    if (description.length > limits.maxDescriptionLength) throw const EditRejected('map.description', 'the description is too long');
    final p = MapProperties.of(map);
    return _props(map, 'setDescription', MapProperties(title: p.title, description: description, layout: p.layout, theme: p.theme));
  }

  Edit setLayout(MindMap map, LayoutConfiguration layout) {
    if (layout.validate() case final why?) throw EditRejected('map.layout', why);
    final p = MapProperties.of(map);
    return _props(map, 'setLayout', MapProperties(title: p.title, description: p.description, layout: layout, theme: p.theme));
  }

  Edit setTheme(MindMap map, MindMapTheme theme) {
    if (theme.validate() case final why?) throw EditRejected('map.theme', why);
    final p = MapProperties.of(map);
    return _props(map, 'setTheme', MapProperties(title: p.title, description: p.description, layout: p.layout, theme: theme));
  }
}

extension EditRelabel on Edit {
  /// The same changes under another label (and optionally another undo
  /// focus).
  Edit relabel(String label, {List<String>? focusOnUndo}) =>
      Edit(label: label, changes: changes, focus: focus, focusOnUndo: focusOnUndo ?? this.focusOnUndo);
}
