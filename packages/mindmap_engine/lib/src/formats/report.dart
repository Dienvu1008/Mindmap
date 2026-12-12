import '../edit/branch.dart';
import '../model/ids.dart';
import '../model/mind_map.dart';
import '../model/node.dart';
import '../model/order_key.dart';
import '../model/relationship.dart';
import '../model/validation.dart';

enum NoteLevel {
  /// Kept, but in another form (an icon kept as metadata, a checkbox as a
  /// flag).
  info,

  /// Not kept (a format feature the map cannot hold, or a line to a node
  /// that does not exist).
  warning,
}

/// Something an import or an export could not carry over as it was. Every
/// such case is reported, with how many times it happened.
final class FormatNote {
  const FormatNote(this.level, this.code, this.message, {this.count = 1});
  final NoteLevel level;
  final String code;
  final String message;
  final int count;
  @override
  String toString() => '${level.name} $code ×$count: $message';
}

/// Counts notes by code while a converter runs.
final class NoteCollector {
  final _notes = <String, (NoteLevel, String, int)>{};

  void add(NoteLevel level, String code, String message) {
    final p = _notes[code];
    _notes[code] = (level, p?.$2 ?? message, (p?.$3 ?? 0) + 1);
  }

  List<FormatNote> get notes =>
      [for (final e in _notes.entries) FormatNote(e.value.$1, e.key, e.value.$2, count: e.value.$3)];
}

/// An imported map, the branches to show folded, and what the import could
/// not carry over.
final class ImportResult {
  const ImportResult(this.map, {this.collapsed = const {}, this.notes = const []});
  final MindMap map;
  final Set<String> collapsed;
  final List<FormatNote> notes;
  bool get hasWarnings => notes.any((n) => n.level == NoteLevel.warning);
}

/// A converted file and what the target format could not hold.
final class ExportResult<T> {
  const ExportResult(this.content, {this.notes = const []});
  final T content;
  final List<FormatNote> notes;
}

/// A file that cannot become a map at all (not the format, too large, too
/// deep). Nothing is imported in part.
final class MindMapImportException implements Exception {
  const MindMapImportException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'MindMapImportException($code: $message)';
}

/// Builds a whole map from a root [BranchSpec]. Keys of the branch nodes
/// are resolved for [relationships] and [collapsedKeys].
(MindMap, Set<String>) mindMapFromBranch(
  BranchSpec root, {
  required String title,
  List<BranchRelationshipSpec> relationships = const [],
  Set<String> collapsedKeys = const {},
  IdGenerator? ids,
  MindMapLimits limits = MindMapLimits.standard,
  NoteCollector? notes,
}) {
  final gen = ids ?? RandomIdGenerator();
  if (root.size > limits.maxNodes) {
    throw MindMapImportException('import.tooLarge', 'the file has ${root.size} nodes; a map has at most ${limits.maxNodes}');
  }
  if (root.depth - 1 > limits.maxDepth) {
    throw MindMapImportException('import.tooDeep', 'the file is ${root.depth - 1} levels deep; a map has at most ${limits.maxDepth}');
  }
  final nodes = <String, MindMapNode>{};
  final byKey = <String, String>{};
  final rootId = gen.newId();
  final stack = <(BranchSpec, String, String?, String)>[(root, rootId, null, firstOrderKey)];
  while (stack.isNotEmpty) {
    final (s, id, parent, key) = stack.removeLast();
    if (s.key != null) byKey[s.key!] = id;
    var text = s.text, notesText = s.notes;
    if (text.length > limits.maxTextLength) {
      // Keep everything: the rest of a long text goes to the notes.
      notes?.add(NoteLevel.info, 'import.longText', 'a text longer than ${limits.maxTextLength} characters was moved to the notes');
      notesText = notesText.isEmpty ? text : '$text\n\n$notesText';
      text = '${text.substring(0, limits.maxTextLength - 1)}…';
    }
    if (notesText.length > limits.maxNotesLength) {
      throw MindMapImportException('import.longNotes', 'a note is longer than ${limits.maxNotesLength} characters');
    }
    nodes[id] = MindMapNode(
      id: id,
      parentId: parent,
      orderKey: key,
      text: text,
      notes: notesText,
      style: s.style,
      tags: s.tags,
      references: s.references,
      metadata: s.metadata,
    );
    final keys = orderKeysBetween(null, null, s.children.length);
    for (var i = s.children.length - 1; i >= 0; i--) {
      stack.add((s.children[i], gen.newId(), id, keys[i]));
    }
  }
  final rels = <String, MindMapRelationship>{};
  for (final r in relationships) {
    final s = byKey[r.sourceKey], t = byKey[r.targetKey];
    if (s == null || t == null || s == t) {
      notes?.add(NoteLevel.warning, 'import.badLink', 'a link to a node that is not in the file was left out');
      continue;
    }
    final id = gen.newId();
    rels[id] = MindMapRelationship(id: id, sourceId: s, targetId: t, type: r.type, label: r.label);
  }
  final t = title.trim().isEmpty ? 'Untitled' : title.trim();
  final map = MindMap(
    id: gen.newId(),
    title: t.length > limits.maxTitleLength ? t.substring(0, limits.maxTitleLength) : t,
    rootId: rootId,
    nodes: nodes,
    relationships: rels,
  );
  final issues = validateMindMap(map, limits: limits);
  if (issues.isNotEmpty) {
    throw MindMapImportException('import.invalid', 'the imported map breaks a rule: ${issues.first.message}');
  }
  return (map, {for (final k in collapsedKeys) if (byKey[k] != null) byKey[k]!});
}
