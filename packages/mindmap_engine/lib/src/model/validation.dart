import 'ids.dart';
import 'mind_map.dart';
import 'order_key.dart';

/// Size limits a map must keep. Hosts may pass stricter ones.
final class MindMapLimits {
  const MindMapLimits({
    this.maxNodes = 20000,
    this.maxDepth = 256,
    this.maxTitleLength = 200,
    this.maxDescriptionLength = 5000,
    this.maxTextLength = 5000,
    this.maxNotesLength = 50000,
    this.maxTagsPerNode = 50,
    this.maxTagLength = 64,
    this.maxReferencesPerNode = 50,
    this.maxMetadataEntries = 64,
    this.maxMetadataValueLength = 4096,
    this.maxRelationships = 10000,
    this.maxLabelLength = 200,
  });

  static const standard = MindMapLimits();

  final int maxNodes;
  final int maxDepth;
  final int maxTitleLength;
  final int maxDescriptionLength;
  final int maxTextLength;
  final int maxNotesLength;
  final int maxTagsPerNode;
  final int maxTagLength;
  final int maxReferencesPerNode;
  final int maxMetadataEntries;
  final int maxMetadataValueLength;
  final int maxRelationships;
  final int maxLabelLength;
}

/// One broken rule. [code] is stable for tests and hosts; [message] is
/// English for logs and developer tools (hosts translate by [code]).
final class MindMapIssue {
  const MindMapIssue(this.code, this.message, {this.nodeId, this.relationshipId});
  final String code;
  final String message;
  final String? nodeId;
  final String? relationshipId;
  @override
  String toString() => '$code: $message';
}

final _typePattern = RegExp(r'^[a-z0-9][a-z0-9_\-]{0,31}$');

/// Whether [type] is a valid relationship type: lower case, 1 to 32 of
/// `a-z 0-9 _ -`.
bool isValidRelationshipType(String type) => _typePattern.hasMatch(type);

/// Checks every rule of a map. An empty list means the map is valid.
///
/// Rules: one root with no parent; every other node has an existing parent
/// and is reachable from the root (so there is no cycle and no orphan);
/// keys and ids agree; ids and order keys are well formed; sizes are within
/// [limits]; relationships join two different existing nodes.
List<MindMapIssue> validateMindMap(MindMap map, {MindMapLimits limits = MindMapLimits.standard}) {
  final out = <MindMapIssue>[];
  void add(String code, String msg, {String? node, String? rel}) =>
      out.add(MindMapIssue(code, msg, nodeId: node, relationshipId: rel));

  if (!isValidId(map.id)) add('map.id', 'the map id is not valid');
  final title = map.title.trim();
  if (title.isEmpty || map.title.length > limits.maxTitleLength) {
    add('map.title', 'a title is 1 to ${limits.maxTitleLength} characters');
  }
  if (map.description.length > limits.maxDescriptionLength) add('map.description', 'the description is too long');
  if (map.layout.validate() case final why?) add('map.layout', why);
  if (map.theme.validate() case final why?) add('map.theme', why);
  if (map.nodes.length > limits.maxNodes) add('map.nodes', 'a map has at most ${limits.maxNodes} nodes');
  if (map.relationships.length > limits.maxRelationships) {
    add('map.relationships', 'a map has at most ${limits.maxRelationships} relationships');
  }

  final root = map.nodes[map.rootId];
  if (root == null) {
    add('root.missing', 'the root node is missing');
    return out;
  }
  if (root.parentId != null) add('root.parent', 'the root has a parent', node: root.id);

  for (final e in map.nodes.entries) {
    final n = e.value;
    if (e.key != n.id) add('node.key', 'a node is stored under another id', node: n.id);
    if (!isValidId(n.id)) add('node.id', 'a node id is not valid', node: n.id);
    if (!isValidOrderKey(n.orderKey)) add('node.orderKey', 'a node has a bad order key', node: n.id);
    if (n.parentId == null && n.id != map.rootId) add('node.secondRoot', 'a node other than the root has no parent', node: n.id);
    if (n.parentId != null && !map.nodes.containsKey(n.parentId)) add('node.parent', 'a node\'s parent is missing', node: n.id);
    if (n.parentId == n.id) add('node.selfParent', 'a node is its own parent', node: n.id);
    if (n.text.length > limits.maxTextLength) add('node.text', 'a node text is too long', node: n.id);
    if (n.notes.length > limits.maxNotesLength) add('node.notes', 'node notes are too long', node: n.id);
    if (n.tags.length > limits.maxTagsPerNode) add('node.tags', 'a node has too many tags', node: n.id);
    for (final t in n.tags) {
      if (t.length > limits.maxTagLength || t.contains('\n')) add('node.tag', 'a tag is too long or has a line break', node: n.id);
    }
    if (n.references.length > limits.maxReferencesPerNode) add('node.references', 'a node has too many references', node: n.id);
    final refKeys = <String>{};
    for (final r in n.references) {
      if (r.validate() case final why?) add('node.reference', why, node: n.id);
      if (!refKeys.add(r.key)) add('node.reference.duplicate', 'a node references the same resource twice', node: n.id);
    }
    if (n.metadata.length > limits.maxMetadataEntries) add('node.metadata', 'a node has too many metadata entries', node: n.id);
    for (final m in n.metadata.entries) {
      if (!isValidId(m.key) || m.value.length > limits.maxMetadataValueLength) {
        add('node.metadata.entry', 'a metadata key is not valid or its value is too long', node: n.id);
      }
    }
    if (n.style.validate() case final why?) add('node.style', why, node: n.id);
  }

  // Reachability: a node in a cycle or under a missing parent is never
  // reached from the root.
  final reached = <String>{};
  var tooDeep = false;
  final stack = <(String, int)>[(map.rootId, 0)];
  while (stack.isNotEmpty) {
    final (id, depth) = stack.removeLast();
    if (!reached.add(id)) continue;
    if (depth > limits.maxDepth) tooDeep = true;
    for (final c in map.childrenOf(id)) {
      stack.add((c.id, depth + 1));
    }
  }
  if (tooDeep) add('map.depth', 'a map is at most ${limits.maxDepth} levels deep');
  for (final id in map.nodes.keys) {
    if (!reached.contains(id)) add('node.unreachable', 'a node is not under the root (a cycle or a missing parent)', node: id);
  }

  for (final e in map.relationships.entries) {
    final r = e.value;
    if (e.key != r.id) add('rel.key', 'a relationship is stored under another id', rel: r.id);
    if (!isValidId(r.id)) add('rel.id', 'a relationship id is not valid', rel: r.id);
    if (!map.nodes.containsKey(r.sourceId) || !map.nodes.containsKey(r.targetId)) {
      add('rel.endpoint', 'a relationship points to a missing node', rel: r.id);
    }
    if (r.sourceId == r.targetId) add('rel.self', 'a relationship joins a node to itself', rel: r.id);
    if (!isValidRelationshipType(r.type)) add('rel.type', 'a relationship type is not valid', rel: r.id);
    if (r.label.length > limits.maxLabelLength) add('rel.label', 'a relationship label is too long', rel: r.id);
  }
  return out;
}

/// Thrown when a map breaks a rule where no partial result makes sense.
final class InvalidMindMapException implements Exception {
  const InvalidMindMapException(this.issues);
  final List<MindMapIssue> issues;
  @override
  String toString() => 'InvalidMindMapException(${issues.take(5).join('; ')}${issues.length > 5 ? '; …' : ''})';
}
