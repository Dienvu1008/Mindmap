import 'package:xml/xml.dart';

import '../edit/branch.dart';
import '../model/ids.dart';
import '../model/mind_map.dart';
import '../model/reference.dart';
import '../model/validation.dart';
import 'report.dart';

/// OPML 2.0 outlines: one `outline` per node (`text`), notes in the common
/// `_note` attribute, a web link as `type="link"` with `url`.
final class OpmlFormat {
  const OpmlFormat({this.limits = MindMapLimits.standard});
  final MindMapLimits limits;

  static const _known = {'text', '_note', 'type', 'url'};

  ImportResult import(String source, {IdGenerator? ids, String? fallbackTitle}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(source);
    } on XmlException catch (e) {
      throw MindMapImportException('opml.xml', 'not readable XML: ${e.message}');
    }
    final opml = doc.rootElement;
    if (opml.name.local != 'opml') throw const MindMapImportException('opml.root', 'not an OPML file');
    final body = opml.getElement('body') ?? (throw const MindMapImportException('opml.body', 'the OPML file has no body'));
    final notes = NoteCollector();
    final head = opml.getElement('head');
    final title = head?.getElement('title')?.innerText.trim();
    for (final h in head?.childElements ?? const <XmlElement>[]) {
      if (h.name.local == 'expansionState') {
        notes.add(NoteLevel.warning, 'opml.expansionState', 'which outlines were expanded was not kept; all are shown');
      }
    }

    final tops = body.childElements.where((e) => e.name.local == 'outline').toList();
    if (tops.isEmpty) throw const MindMapImportException('opml.empty', 'the OPML file has no outlines');
    final count = body.findAllElements('outline').length;
    if (count + 1 > limits.maxNodes) {
      throw MindMapImportException('import.tooLarge', 'the file has $count outlines; a map has at most ${limits.maxNodes} nodes');
    }

    BranchSpec read(XmlElement e, int depth) {
      if (depth > limits.maxDepth + 1) {
        throw MindMapImportException('import.tooDeep', 'the outline is deeper than ${limits.maxDepth} levels');
      }
      final text = e.getAttribute('text');
      if (text == null) notes.add(NoteLevel.info, 'opml.noText', 'an outline without text was imported as an empty node');
      final refs = <ResourceReference>[];
      final url = e.getAttribute('url');
      if (url != null && url.isNotEmpty && url.length <= ResourceReference.maxIdLength) {
        refs.add(ResourceReference(kind: 'url', id: url));
      }
      final extra = <String, String>{};
      for (final a in e.attributes) {
        if (_known.contains(a.name.local)) continue;
        extra['opml.${a.name.local}'] = a.value;
      }
      if (extra.isNotEmpty) {
        notes.add(NoteLevel.info, 'opml.attribute', 'outline attributes the map does not use were kept as node metadata');
      }
      final meta = {
        for (final x in extra.entries)
          if (isValidId(x.key) && x.value.length <= limits.maxMetadataValueLength) x.key: x.value
      };
      if (meta.length < extra.length || meta.length > limits.maxMetadataEntries) {
        notes.add(NoteLevel.warning, 'opml.attributeDropped', 'an outline attribute with an unusual name or a long value was left out');
      }
      for (final c in e.childElements) {
        if (c.name.local != 'outline') notes.add(NoteLevel.warning, 'opml.element', 'an element other than an outline was left out');
      }
      return BranchSpec(
        text: text ?? '',
        notes: e.getAttribute('_note') ?? '',
        references: refs,
        metadata: meta.length > limits.maxMetadataEntries ? const {} : meta,
        children: [for (final c in e.childElements) if (c.name.local == 'outline') read(c, depth + 1)],
      );
    }

    final BranchSpec root;
    if (tops.length == 1) {
      root = read(tops.single, 0);
    } else {
      notes.add(NoteLevel.info, 'opml.manyTops', 'the file had several top outlines; they were put under one root');
      root = BranchSpec(text: title ?? fallbackTitle ?? 'Outline', children: [for (final t in tops) read(t, 1)]);
    }
    final (map, _) = mindMapFromBranch(root,
        title: title?.isNotEmpty == true ? title! : (fallbackTitle ?? root.text), ids: ids, limits: limits, notes: notes);
    return ImportResult(map, notes: notes.notes);
  }

  ExportResult<String> export(MindMap map) {
    final notes = NoteCollector();
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8"');
    b.element('opml', attributes: {'version': '2.0'}, nest: () {
      b.element('head', nest: () => b.element('title', nest: map.title));
      b.element('body', nest: () {
        void write(String id) {
          final n = map.node(id)!;
          if (!n.style.isEmpty) notes.add(NoteLevel.warning, 'opml.style', 'node styles cannot be written to OPML');
          if (n.tags.isNotEmpty) notes.add(NoteLevel.warning, 'opml.tags', 'tags cannot be written to OPML');
          final urls = [for (final r in n.references) if (r.kind == 'url') r];
          if (n.references.length > (urls.isEmpty ? 0 : 1)) {
            notes.add(NoteLevel.warning, 'opml.references', 'only one web link per node can be written to OPML');
          }
          final attrs = <String, String>{
            'text': n.text,
            if (n.notes.isNotEmpty) '_note': n.notes,
            if (urls.isNotEmpty) 'type': 'link',
            if (urls.isNotEmpty) 'url': urls.first.id,
            for (final m in n.metadata.entries)
              if (m.key.startsWith('opml.') && !_known.contains(m.key.substring(5))) m.key.substring(5): m.value,
          };
          b.element('outline', attributes: attrs, nest: () {
            for (final c in map.childrenOf(id)) {
              write(c.id);
            }
          });
        }

        write(map.rootId);
      });
    });
    if (map.relationships.isNotEmpty) {
      for (var i = 0; i < map.relationships.length; i++) {
        notes.add(NoteLevel.warning, 'opml.relationships', 'links between nodes cannot be written to OPML');
      }
    }
    return ExportResult(b.buildDocument().toXmlString(pretty: true, indent: '  '), notes: notes.notes);
  }
}
