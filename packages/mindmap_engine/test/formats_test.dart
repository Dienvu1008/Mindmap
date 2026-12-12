import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  List<String> outline(MindMap m) => [for (final n in m.preorder()) '${'  ' * m.depthOf(n.id)!}${n.text}|${n.notes}'];

  group('OPML', () {
    const opml = OpmlFormat();

    test('round trip of the tree, notes, links and multi-line text', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setNotes(s.map, 'A', 'note & <more>'));
      m = applyEdit(m, s.cmds.setText(m, 'B', 'two\nlines "quoted"'));
      m = applyEdit(m, s.cmds.addReference(m, 'C', const ResourceReference(kind: 'url', id: 'https://example.org/?a=1&b=2')));
      final out = opml.export(m);
      final back = opml.import(out.content);
      expect(outline(back.map), outline(m));
      expect(back.map.title, 'Small');
      expect(back.map.childrenOf(back.map.rootId)[2].references.single.id, 'https://example.org/?a=1&b=2');
    });

    test('what OPML cannot hold is reported on export', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setTags(s.map, 'A', ['t']));
      m = applyEdit(m, s.cmds.addRelationship(m, 'A', 'B'));
      final codes = opml.export(m).notes.map((n) => n.code);
      expect(codes, containsAll(['opml.tags', 'opml.relationships']));
    });

    test('several top outlines go under one root; unknown attributes are kept', () {
      const src = '''<?xml version="1.0"?>
<opml version="2.0"><head><title>Plan</title><expansionState>1,2</expansionState></head>
<body>
  <outline text="One" created="Mon, 01 Jan 2026" isComment="false"><outline text="One.1"/></outline>
  <outline text="Two"/>
</body></opml>''';
      final r = opml.import(src);
      expect(outline(r.map), ['Plan|', '  One|', '    One.1|', '  Two|']);
      final one = r.map.childrenOf(r.map.rootId).first;
      expect(one.metadata, {'opml.created': 'Mon, 01 Jan 2026', 'opml.isComment': 'false'});
      final codes = r.notes.map((n) => n.code);
      expect(codes, containsAll(['opml.manyTops', 'opml.attribute', 'opml.expansionState']));
      // Kept attributes are written back.
      expect(opml.export(r.map).content, contains('created="Mon, 01 Jan 2026"'));
    });

    test('bad files are refused', () {
      expect(() => opml.import('<html/>'), throwsA(isA<MindMapImportException>()));
      expect(() => opml.import('not xml <'), throwsA(isA<MindMapImportException>()));
      expect(() => opml.import('<opml><body/></opml>'), throwsA(isA<MindMapImportException>()));
      final big = '<opml><body>${'<outline text="x"/>' * 30}</body></opml>';
      expect(() => const OpmlFormat(limits: MindMapLimits(maxNodes: 10)).import(big),
          throwsA(isA<MindMapImportException>().having((e) => e.code, 'code', 'import.tooLarge')));
    });
  });

  group('Markdown outline', () {
    const md = MarkdownOutlineFormat();

    test('round trip, with text that looks like Markdown', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setText(s.map, 'A', '[x] not a task\n- not an item\n# not a heading'));
      m = applyEdit(m, s.cmds.setNotes(m, 'A', 'first\n\n> quoted'));
      m = applyEdit(m, s.cmds.setText(m, 'A1', ''));
      m = applyEdit(m, s.cmds.setText(m, 'B', r'\backslash and C#'));
      m = applyEdit(m, s.cmds.setText(m, m.rootId, 'Root\nsecond root line'));
      m = applyEdit(m, s.cmds.setNotes(m, m.rootId, 'root note'));
      final out = md.export(m).content;
      final back = md.import(out);
      expect(outline(back.map), outline(m), reason: out);
    });

    test('headings, other bullets, numbers, tabs and task boxes', () {
      const src = '''Intro paragraph.
# Trip
## Before
- Book flights
  1. Compare prices
\t* Check bags
- [x] Passport
## During
+ Visit
''';
      final r = md.import(src);
      expect(outline(r.map), [
        'Trip|Intro paragraph.',
        '  Before|',
        '    Book flights|',
        '      Compare prices|',
        '        Check bags|', // a tab is 4 spaces: deeper than "1." at 2
        '    Passport|',
        '  During|',
        '    Visit|',
      ]);
      final passport = r.map.preorder().firstWhere((n) => n.text == 'Passport');
      expect(passport.metadata, {'md.task': 'done'});
      expect(r.notes.map((n) => n.code), containsAll(['markdown.task', 'markdown.preamble']));
    });

    test('a branch exports as its own outline', () {
      final s = smallMap();
      expect(md.exportBranch(s.map, 'A').content, '# A\n\n- A1\n- A2\n');
    });

    test('empty input is refused', () {
      expect(() => md.import('\n\n'), throwsA(isA<MindMapImportException>()));
    });
  });

  group('FreeMind', () {
    const fm = FreeMindFormat();
    const src = '''<map version="1.0.1">
<attribute_registry/>
<node ID="ID_1" TEXT="Root" CREATED="1">
  <node ID="ID_2" TEXT="Plain" POSITION="right" FOLDED="true" COLOR="#ff0000" STYLE="bubble" LINK="https://freemind.example">
    <font BOLD="true" SIZE="18" NAME="Arial"/>
    <icon BUILTIN="idea"/><icon BUILTIN="unknown-icon"/>
    <attribute NAME="owner" VALUE="Dien"/>
    <node ID="ID_3" TEXT="Child"/>
    <arrowlink DESTINATION="ID_4"/>
    <edge STYLE="bezier"/>
  </node>
  <node ID="ID_4" POSITION="left" LINK="#ID_3">
    <richcontent TYPE="NODE"><html><head><style>p{}</style></head><body><p>Rich <b>text</b></p><p>line two</p></body></html></richcontent>
    <richcontent TYPE="NOTE"><html><body><ul><li>note a</li><li>note b</li></ul></body></html></richcontent>
    <cloud COLOR="#eeeeee"/>
  </node>
</node>
</map>''';

    test('text, rich text, notes, folding, links, icons, attributes and styles are kept', () {
      final r = fm.import(src);
      final m = r.map;
      expect(outline(m), ['Root|', '  Plain|', '    Child|', '  Rich text\nline two|• note a\n• note b']);
      final plain = m.childrenOf(m.rootId).first;
      expect(r.collapsed, {plain.id});
      expect(plain.references.single, const ResourceReference(kind: 'url', id: 'https://freemind.example'));
      expect(plain.style.textColor, const ArgbColor(0xFFFF0000));
      expect(plain.style.shape, NodeShape.roundedRectangle);
      expect(plain.style.bold, isTrue);
      expect(plain.style.fontScale, 150);
      expect(plain.style.icon, '💡');
      expect(plain.metadata['freemind.icons'], 'idea,unknown-icon');
      expect(plain.metadata['freemind.attributes'], '[["owner","Dien"]]');
      expect(m.relationships, hasLength(2), reason: 'an arrowlink and a #ID link');
      final codes = r.notes.map((n) => n.code).toSet();
      expect(codes, containsAll(['freemind.edge', 'freemind.cloud', 'freemind.position', 'freemind.mapElement', 'freemind.font', 'freemind.times']));
      expect(r.hasWarnings, isTrue);
    });

    test('a link to a missing node is reported, not dropped silently', () {
      final r = fm.import('<map><node ID="a" TEXT="R"><arrowlink DESTINATION="nope"/></node></map>');
      expect(r.map.relationships, isEmpty);
      expect(r.notes.map((n) => n.code), contains('import.badLink'));
    });

    test('bad files are refused', () {
      expect(() => fm.import('<opml/>'), throwsA(isA<MindMapImportException>()));
      expect(() => fm.import('<map/>'), throwsA(isA<MindMapImportException>()));
    });
  });

  group('SVG', () {
    test('every shown node, line and link is drawn; text is escaped', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setText(s.map, 'A', 'a < b & "c"'));
      m = applyEdit(m, s.cmds.addRelationship(m, 'A1', 'B1', label: 'rel'));
      final l = computeLayout(m, collapsed: {'B'});
      final out = const SvgExporter().export(m, l);
      expect(out.content, startsWith('<?xml'));
      expect(out.content, contains('a &lt; b &amp; &quot;c&quot;'));
      expect('<tspan'.allMatches(out.content).length, l.boxes.length);
      expect(out.notes.map((n) => n.code), contains('svg.hiddenLink'));
      expect(out.content, contains('>1</text>'), reason: 'the folded count');
      // Deterministic.
      expect(const SvgExporter().export(m, computeLayout(m, collapsed: {'B'})).content, out.content);
    });
  });
}
