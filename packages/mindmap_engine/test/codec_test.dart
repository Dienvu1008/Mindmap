import 'dart:convert';

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  const codec = MindMapCodec();

  MindMap rich() {
    final s = smallMap();
    var m = s.map;
    m = applyEdit(m, s.cmds.setNotes(m, 'A', 'Line 1\nLine "2" <b>'));
    m = applyEdit(m, s.cmds.setTags(m, 'A', ['z', 'a']));
    m = applyEdit(m, s.cmds.updateStyle(m, ['A'], (st) => st.copyWith(textColor: const ArgbColor(0xFF112233), shape: NodeShape.ellipse, bold: true)));
    m = applyEdit(m, s.cmds.addReference(m, 'B', const ResourceReference(kind: 'document', id: 'doc-1', title: 'Spec')));
    m = applyEdit(m, s.cmds.setMetadata(m, 'C', 'x.b', '2'));
    m = applyEdit(m, s.cmds.setMetadata(m, 'C', 'x.a', '1'));
    m = applyEdit(m, s.cmds.addRelationship(m, 'A1', 'B1', label: 'see', style: const RelationshipStyle(line: LineStyle.dotted, arrow: ArrowStyle.both)));
    m = applyEdit(m, s.cmds.setLayout(m, const LayoutConfiguration(type: LayoutType.balanced, horizontalSpacing: 60)));
    return m.copyWith(
      description: 'A map',
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      updatedAt: DateTime.utc(2026, 1, 3),
      extensions: {'host': {'z': 1, 'a': [true, null, 'x']}},
    );
  }

  test('round trip keeps every field', () {
    final m = rich();
    final text = codec.encode(m);
    final back = codec.decode(text);
    expect(codec.encode(back), text);
    expect(back.node('A')!.notes, 'Line 1\nLine "2" <b>');
    expect(back.node('A')!.tags, ['a', 'z']);
    expect(back.node('A')!.style.shape, NodeShape.ellipse);
    expect(back.node('B')!.references.single, const ResourceReference(kind: 'document', id: 'doc-1', title: 'Spec'));
    expect(back.relationships.values.single.style.arrow, ArrowStyle.both);
    expect(back.layout.type, LayoutType.balanced);
    expect(back.createdAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    expect(back.extensions, {'host': {'a': [true, null, 'x'], 'z': 1}});
    expect(texts(back, back.rootId), ['A', 'B', 'C']);
  });

  test('the same content always gives the same bytes', () {
    final m = rich();
    // The same nodes and relationships, inserted in another order.
    final shuffled = MindMap(
      id: m.id,
      title: m.title,
      description: m.description,
      rootId: m.rootId,
      nodes: Map.fromEntries(m.nodes.entries.toList().reversed),
      relationships: Map.fromEntries(m.relationships.entries.toList().reversed),
      layout: m.layout,
      theme: m.theme,
      createdAt: m.createdAt,
      updatedAt: m.updatedAt,
      extensions: {'host': {'a': [true, null, 'x'], 'z': 1}},
    );
    expect(codec.encode(shuffled), codec.encode(m));
  });

  test('property: random maps round-trip byte for byte', () {
    for (var seed = 1; seed <= 30; seed++) {
      final m = randomMap(80, seed: seed, relationships: 10);
      final t = codec.encode(m);
      expect(codec.encode(codec.decode(t)), t, reason: 'seed $seed');
      expect(codec.encode(codec.decode(codec.encode(m, pretty: true))), t, reason: 'pretty seed $seed');
    }
  });

  test('a newer format is refused whole', () {
    final j = jsonDecode(codec.encode(rich())) as Map<String, Object?>;
    j['formatVersion'] = mindMapFormatVersion + 1;
    j['futureField'] = {'anything': true};
    expect(() => codec.decode(jsonEncode(j)), throwsA(isA<UnsupportedMindMapVersion>()));
  });

  test('older formats go through the migrations, in order', () {
    // A codec at version 3 with two steps: v1 renamed "title" to "name",
    // v2 had no layout spacing.
    final v3 = MindMapCodec(currentVersion: 3, migrations: [
      MindMapMigration(2, (j) => j),
      MindMapMigration(1, (j) {
        final name = j['name'];
        return {...j}
          ..remove('name')
          ..['title'] = name;
      }),
    ]);
    final current = jsonDecode(codec.encode(smallMap().map)) as Map<String, Object?>;
    final old = {...current, 'formatVersion': 1, 'name': current['title']}..remove('title');
    final m = v3.decode(jsonEncode(old));
    expect(m.title, 'Small');
    expect(() => const MindMapCodec(currentVersion: 2).decode(jsonEncode(old)), throwsA(isA<MindMapFormatException>()),
        reason: 'no migration from 1');
  });

  group('malformed input is refused, never read in part', () {
    final good = jsonDecode(codec.encode(rich())) as Map<String, Object?>;
    Map<String, Object?> copy() => jsonDecode(jsonEncode(good)) as Map<String, Object?>;
    Map<String, Object?> root(Map<String, Object?> j) => j['root'] as Map<String, Object?>;
    List<Object?> kids(Map<String, Object?> n) => n['children'] as List<Object?>;

    final cases = <String, Object Function()>{
      'not JSON': () => '{',
      'an array': () => '[]',
      'another format': () => jsonEncode({...copy(), 'format': 'xmind'}),
      'no version': () => jsonEncode(copy()..remove('formatVersion')),
      'an unknown top field': () => jsonEncode({...copy(), 'extra': 1}),
      'an unknown node field': () {
        final j = copy();
        root(j)['color'] = 'red';
        return jsonEncode(j);
      },
      'a duplicate node id': () {
        final j = copy();
        (kids(root(j))[1] as Map<String, Object?>)['id'] = 'A';
        return jsonEncode(j);
      },
      'a bad order key': () {
        final j = copy();
        (kids(root(j))[0] as Map<String, Object?>)['key'] = 'a0';
        return jsonEncode(j);
      },
      'a relationship to a missing node': () {
        final j = copy();
        ((j['relationships'] as List)[0] as Map<String, Object?>)['target'] = 'ghost';
        return jsonEncode(j);
      },
      'a self relationship': () {
        final j = copy();
        final r = (j['relationships'] as List)[0] as Map<String, Object?>;
        r['target'] = r['source'];
        return jsonEncode(j);
      },
      'a bad colour': () {
        final j = copy();
        ((kids(root(j))[0] as Map<String, Object?>)['style'] as Map<String, Object?>)['text'] = 'blue';
        return jsonEncode(j);
      },
      'an unknown shape': () {
        final j = copy();
        ((kids(root(j))[0] as Map<String, Object?>)['style'] as Map<String, Object?>)['shape'] = 'star';
        return jsonEncode(j);
      },
      'a wrong type': () {
        final j = copy();
        root(j)['text'] = 42;
        return jsonEncode(j);
      },
      'a local time': () => jsonEncode({...copy(), 'createdAt': '2026-01-01T00:00:00'}),
      'an empty title': () => jsonEncode({...copy(), 'title': ''}),
      'a bad id': () => jsonEncode({...copy(), 'id': 'has space'}),
      'tags not a list': () {
        final j = copy();
        (kids(root(j))[0] as Map<String, Object?>)['tags'] = 'a,b';
        return jsonEncode(j);
      },
      'metadata not text': () {
        final j = copy();
        (kids(root(j))[2] as Map<String, Object?>)['meta'] = {'x.a': 1};
        return jsonEncode(j);
      },
    };
    for (final e in cases.entries) {
      test(e.key, () {
        expect(() => codec.decode(e.value() as String), throwsA(isA<MindMapFormatException>()));
      });
    }
  });

  test('depth and size limits hold when reading', () {
    final deep = chainMap(256);
    expect(codec.decode(codec.encode(deep)).maxDepth, 256);
    final tooDeep = chainMap(257);
    expect(validateMindMap(tooDeep).map((i) => i.code), contains('map.depth'));
    expect(() => codec.encode(tooDeep), throwsA(isA<InvalidMindMapException>()));
    final text = const MindMapCodec(limits: MindMapLimits(maxDepth: 300)).encode(tooDeep);
    expect(() => codec.decode(text), throwsA(isA<MindMapFormatException>()));
    final small = const MindMapCodec(limits: MindMapLimits(maxNodes: 5));
    expect(() => small.decode(codec.encode(smallMap().map)), throwsA(isA<MindMapFormatException>()));
  });

  test('an invalid map is never written', () {
    final m = smallMap().map;
    final broken = m.copyWith(nodes: {...m.nodes, 'X': MindMapNode(id: 'X', parentId: 'ghost', orderKey: 'V')});
    expect(() => codec.encode(broken), throwsA(isA<InvalidMindMapException>()));
  });

  test('validation finds cycles, orphans and second roots', () {
    final m = smallMap().map;
    final cyc = m.copyWith(nodes: {
      ...m.nodes,
      'P': MindMapNode(id: 'P', parentId: 'Q', orderKey: 'V'),
      'Q': MindMapNode(id: 'Q', parentId: 'P', orderKey: 'V'),
      'R': MindMapNode(id: 'R', parentId: null, orderKey: 'V'),
    });
    final codes = validateMindMap(cyc).map((i) => i.code).toSet();
    expect(codes, containsAll(['node.unreachable', 'node.secondRoot']));
    expect(validateMindMap(m), isEmpty);
  });

  test('view state stays out of the content and reads damaged values safely', () {
    final v = MindMapViewState(zoom: 2, panX: 10, collapsed: {'B', 'A'}, focusId: 'A');
    final back = MindMapViewState.fromJson(jsonDecode(jsonEncode(v.toJson())));
    expect(back.zoom, 2);
    expect(back.collapsed, {'A', 'B'});
    expect(MindMapViewState.fromJson('garbage').zoom, 1);
    expect(MindMapViewState.fromJson({'zoom': 'x', 'collapsed': [1, 'A']}).collapsed, {'A'});
    final pruned = back.prunedTo(smallMap().map);
    expect(pruned.collapsed, {'A', 'B'});
    expect(MindMapViewState(collapsed: {'C', 'gone'}).prunedTo(smallMap().map).collapsed, isEmpty, reason: 'C has no children');
  });
}
