import '../edit/branch.dart';
import '../model/ids.dart';
import '../model/mind_map.dart';
import '../model/validation.dart';
import 'report.dart';

/// A Markdown outline: the root as a `#` heading, the tree as nested `-`
/// lists indented by two spaces. A node's further lines follow its item,
/// indented; its notes follow as indented `>` lines.
///
/// Import also reads `##`… headings (each a level), `*`, `+`, `1.` and
/// `1)` items, any consistent indentation, task boxes (`- [x]`), and keeps
/// every other line as notes of the node above it, so nothing is lost.
final class MarkdownOutlineFormat {
  const MarkdownOutlineFormat({this.limits = MindMapLimits.standard});
  final MindMapLimits limits;

  // A closing run of `#` only counts after a space (CommonMark), so `C#`
  // keeps its `#`.
  static final _heading = RegExp(r'^(#{1,6})\s+(.*?)(?:\s+#+)?\s*$');
  static final _special = RegExp(r'^\s*([-*+>#\\]|\d{1,9}[.)])');
  static final _item = RegExp(r'^(\s*)([-*+]|\d{1,9}[.)])\s+(.*)$');
  static final _task = RegExp(r'^\[([ xX])\]\s+(.*)$');

  ImportResult import(String source, {IdGenerator? ids, String fallbackTitle = 'Outline'}) {
    final notes = NoteCollector();
    final lines = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

    // A mutable tree while reading.
    final root = _Draft(null);
    final headingStack = <(_Draft, int)>[(root, 0)]; // (node, heading level)
    var listStack = <(_Draft, int)>[]; // (node, indent)
    _Draft? last;
    var rootNamed = false;
    var inFence = false;
    var count = 0;

    for (final raw in lines) {
      final line = raw.replaceAll('\t', '    ');
      if (line.trimLeft().startsWith('```')) {
        inFence = !inFence;
        (last ?? root).addNote(line.trimLeft());
        continue;
      }
      if (inFence) {
        (last ?? root).addNote(line);
        continue;
      }
      if (line.trim().isEmpty) continue;
      final h = _heading.firstMatch(line);
      if (h != null) {
        final level = h[1]!.length;
        final text = h[2]!;
        if (level == 1 && !rootNamed && root.children.isEmpty) {
          root.text = text;
          rootNamed = true;
          last = root;
          listStack = [];
          continue;
        }
        while (headingStack.length > 1 && headingStack.last.$2 >= level) {
          headingStack.removeLast();
        }
        final d = _Draft(text);
        headingStack.last.$1.children.add(d);
        headingStack.add((d, level));
        listStack = [];
        last = d;
        if (++count > limits.maxNodes) throw _tooLarge();
        continue;
      }
      final m = _item.firstMatch(line);
      if (m != null) {
        final indent = m[1]!.length;
        var text = m[3]!;
        final d = _Draft(text);
        final t = _task.firstMatch(text);
        if (t != null) {
          d.text = t[2]!;
          d.meta['md.task'] = t[1] == ' ' ? 'open' : 'done';
          notes.add(NoteLevel.info, 'markdown.task', 'task boxes were kept as node metadata (md.task)');
        }
        while (listStack.isNotEmpty && listStack.last.$2 >= indent) {
          listStack.removeLast();
        }
        final parent = listStack.isEmpty ? headingStack.last.$1 : listStack.last.$1;
        parent.children.add(d);
        listStack.add((d, indent));
        last = d;
        if (++count > limits.maxNodes) throw _tooLarge();
        continue;
      }
      // Any other line belongs to the node above it.
      final target = last ?? root;
      final trimmed = line.trimLeft();
      final continuesItem = listStack.isNotEmpty &&
          identical(target, listStack.last.$1) &&
          line.length - trimmed.length > listStack.last.$2;
      final continuesRoot = identical(target, root) && rootNamed && root.children.isEmpty;
      if (trimmed.startsWith('>')) {
        target.addNote(trimmed.substring(1).startsWith(' ') ? trimmed.substring(2) : trimmed.substring(1));
      } else if (target.notes.isEmpty && (continuesItem || continuesRoot)) {
        // A line right under an item (indented) or the root heading
        // continues its text.
        target.text = '${target.text}\n${_unescape(trimmed)}';
      } else {
        target.addNote(trimmed);
        if (last == null) notes.add(NoteLevel.info, 'markdown.preamble', 'text before the first heading or item became notes of the root');
      }
    }
    if (count == 0 && !rootNamed) throw const MindMapImportException('markdown.empty', 'no headings or list items were found');
    root.text ??= fallbackTitle;
    final spec = root.toSpec(limits.maxDepth + 1);
    final (map, _) = mindMapFromBranch(spec, title: root.text!, ids: ids, limits: limits, notes: notes);
    return ImportResult(map, notes: notes.notes);
  }

  MindMapImportException _tooLarge() =>
      MindMapImportException('import.tooLarge', 'the outline has more than ${limits.maxNodes} items');

  ExportResult<String> export(MindMap map) {
    final notes = NoteCollector();
    final out = StringBuffer();
    final root = map.root;
    out.writeln('# ${_oneLine(root.text.isEmpty ? map.title : root.text)}');
    for (final l in root.text.split('\n').skip(1)) {
      out.writeln(_escapeLine(l));
    }
    if (root.notes.isNotEmpty) {
      out.writeln();
      for (final l in root.notes.split('\n')) {
        out.writeln('> $l');
      }
    }
    if (map.childrenOf(map.rootId).isNotEmpty) out.writeln();
    for (final n in map.preorder().skip(1)) {
      final depth = map.depthOf(n.id)! - 1;
      final pad = '  ' * depth;
      final textLines = n.text.split('\n');
      out.writeln('$pad- ${_escapeItem(textLines.first)}');
      for (final l in textLines.skip(1)) {
        out.writeln('$pad  ${_escapeLine(l)}');
      }
      if (n.notes.isNotEmpty) {
        for (final l in n.notes.split('\n')) {
          out.writeln('$pad  > $l');
        }
      }
      if (!n.style.isEmpty) notes.add(NoteLevel.warning, 'markdown.style', 'node styles cannot be written to Markdown');
      if (n.tags.isNotEmpty) notes.add(NoteLevel.warning, 'markdown.tags', 'tags cannot be written to Markdown');
      if (n.references.isNotEmpty) notes.add(NoteLevel.warning, 'markdown.references', 'references cannot be written to Markdown');
    }
    for (var i = 0; i < map.relationships.length; i++) {
      notes.add(NoteLevel.warning, 'markdown.relationships', 'links between nodes cannot be written to Markdown');
    }
    return ExportResult(out.toString(), notes: notes.notes);
  }

  /// The branch at [nodeId] as an outline, that node as the `#` heading
  /// (for "convert a branch to a document").
  ExportResult<String> exportBranch(MindMap map, String nodeId) {
    final sub = map.subtreeIds(nodeId);
    final n = map.node(nodeId)!;
    final title = n.text.trim().isEmpty ? map.title : n.text.split('\n').first;
    final branch = MindMap(
      id: map.id,
      title: title.length > 200 ? title.substring(0, 200) : title,
      rootId: nodeId,
      nodes: {for (final id in sub) id: id == nodeId ? n.copyWith(toRoot: true) : map.node(id)!},
      relationships: {
        for (final r in map.relationships.values)
          if (sub.contains(r.sourceId) && sub.contains(r.targetId)) r.id: r
      },
      theme: map.theme,
    );
    return export(branch);
  }

  static String _oneLine(String s) => s.split('\n').first;

  /// An item text that would read back as a task box, or that starts with
  /// the escape character, gets a `\` in front; an empty one is written as
  /// a zero-width space.
  static String _escapeItem(String s) => s.startsWith('[') || s.startsWith('\\') ? '\\$s' : (s.isEmpty ? '\u200b' : s);

  /// A further line of a text that would read back as an item, a heading,
  /// a note or blank gets a `\` in front.
  static String _escapeLine(String s) => _special.hasMatch(s) || s.trim().isEmpty ? '\\$s' : s;

  static String _unescape(String s) => s.startsWith('\\') ? s.substring(1) : s;
}

final class _Draft {
  _Draft(this.text);
  String? text;
  final children = <_Draft>[];
  final meta = <String, String>{};
  final _notes = <String>[];
  String get notes => _notes.join('\n');
  void addNote(String line) => _notes.add(line);

  BranchSpec toSpec(int maxDepth) {
    // Iterative: build children before parents.
    final order = <(_Draft, int)>[];
    final stack = <(_Draft, int)>[(this, 0)];
    while (stack.isNotEmpty) {
      final (d, depth) = stack.removeLast();
      if (depth > maxDepth) {
        throw MindMapImportException('import.tooDeep', 'the outline is deeper than ${maxDepth - 1} levels');
      }
      order.add((d, depth));
      for (final c in d.children) {
        stack.add((c, depth + 1));
      }
    }
    final built = <_Draft, BranchSpec>{};
    for (final (d, _) in order.reversed) {
      var text = d.text ?? '';
      if (!identical(d, this) && text.startsWith('\\')) text = text.substring(1);
      if (text == '\u200b') text = '';
      built[d] = BranchSpec(
        text: text,
        notes: d.notes,
        metadata: d.meta,
        children: [for (final c in d.children) built[c]!],
      );
    }
    return built[this]!;
  }
}
