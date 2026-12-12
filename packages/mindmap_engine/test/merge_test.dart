import 'dart:math';

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'm'));
  MindMap edit(MindMap m, Edit Function(MindMap) f) => applyEdit(m, f(m));

  test('edits of different nodes on two devices are both kept, with no conflict', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.setText(m, 'A1', 'from A'));
    final b = edit(base, (m) => cmds.setText(m, 'B1', 'from B'));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.a);
    expect(r.isClean, isTrue);
    expect(r.map.node('A1')!.text, 'from A');
    expect(r.map.node('B1')!.text, 'from B');
  });

  test('different fields of one node merge; the same field takes the preferred side and reports the other', () {
    final base = smallMap().map;
    var a = edit(base, (m) => cmds.setText(m, 'A', 'text A'));
    a = edit(a, (m) => cmds.setTags(m, 'A', ['a']));
    var b = edit(base, (m) => cmds.setNotes(m, 'A', 'notes B'));
    b = edit(b, (m) => cmds.setTags(m, 'A', ['b']));
    b = edit(b, (m) => cmds.setText(m, 'A', 'text B'));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.b);
    final n = r.map.node('A')!;
    expect(n.text, 'text B');
    expect(n.notes, 'notes B');
    expect(n.tags, ['a', 'b']);
    final c = r.conflicts.single;
    expect((c.kind, c.nodeId, c.field, c.other), (MergeConflictKind.nodeField, 'A', 'text', 'text A'));
  });

  test('a node deleted on one side and edited on the other is kept', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.delete(m, ['A']));
    final b = edit(base, (m) => cmds.setText(m, 'A2', 'still needed'));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.a);
    expect(r.map.node('A2')!.text, 'still needed');
    expect(r.conflicts.map((c) => c.kind), containsAll([MergeConflictKind.editedDeleted, MergeConflictKind.reparented]));
    expect(r.map.node('A2')!.parentId, r.map.rootId, reason: 'its parent A was deleted');
    expect(r.map.contains('A1'), isFalse, reason: 'A1 was not edited: its deletion stands');
  });

  test('two moves that would make a loop are resolved the same way whichever side merges', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.move(m, ['A'], parentId: 'B1'));
    final b = edit(base, (m) => cmds.move(m, ['B'], parentId: 'A2'));
    final r1 = mergeMindMaps(base, a, b, prefer: MergeSide.a);
    final r2 = mergeMindMaps(base, b, a, prefer: MergeSide.b);
    expect(validateMindMap(r1.map), isEmpty);
    expect(r1.conflicts.map((c) => c.kind), contains(MergeConflictKind.cycleBroken));
    expect(const MindMapCodec().encode(r1.map), const MindMapCodec().encode(r2.map));
  });

  test('a relationship to a node deleted on the other side is reported, not kept', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.addRelationship(m, 'A1', 'C'));
    final b = edit(base, (m) => cmds.delete(m, ['C']));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.a);
    expect(r.map.relationships, isEmpty);
    final d = r.conflicts.singleWhere((c) => c.kind == MergeConflictKind.relationshipDropped);
    expect((d.other as MindMapRelationship).targetId, 'C');
  });

  test('map properties merge by field', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.setTitle(m, 'New title'));
    final b = edit(base, (m) => cmds.setLayout(m, m.layout.copyWith(type: LayoutType.radial)));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.b);
    expect((r.map.title, r.map.layout.type, r.isClean), ('New title', LayoutType.radial, true));
  });

  test('mergeEdit turns a device\'s copy into the merge', () {
    final base = smallMap().map;
    final a = edit(base, (m) => cmds.setText(m, 'A1', 'x'));
    final b = edit(base, (m) => cmds.addChild(m, 'C', text: 'new'));
    final r = mergeMindMaps(base, a, b, prefer: MergeSide.a);
    final applied = applyEdit(a, mergeEdit(a, r), fullCheck: true);
    expect(const MindMapCodec().encode(applied), const MindMapCodec().encode(r.map));
  });

  test('property: random concurrent edits always merge into a valid map that is the same for both orders', () {
    for (var seed = 1; seed <= 40; seed++) {
      final rnd = Random(seed);
      final base = randomMap(30, seed: seed, relationships: 4);
      MindMap randomEdits(MindMap m, String prefix) {
        final c = MindMapCommands(ids: SequentialIdGenerator(prefix: prefix));
        for (var i = 0; i < 15; i++) {
          final ids = m.nodes.keys.toList()..sort();
          String pick() => ids[rnd.nextInt(ids.length)];
          try {
            m = applyEdit(m, switch (rnd.nextInt(7)) {
              0 => c.setText(m, pick(), '$prefix$i'),
              1 => c.addChild(m, pick(), text: '$prefix new $i'),
              2 => c.delete(m, [pick()]),
              3 => c.move(m, [pick()], parentId: pick()),
              4 => c.addRelationship(m, pick(), pick()),
              5 => c.setTags(m, pick(), [prefix]),
              _ => c.setNotes(m, pick(), '$prefix notes $i'),
            });
          } on EditRejected {
            // skip
          }
        }
        return m;
      }

      final a = randomEdits(base, 'a');
      final b = randomEdits(base, 'b');
      final r1 = mergeMindMaps(base, a, b, prefer: MergeSide.a);
      final r2 = mergeMindMaps(base, b, a, prefer: MergeSide.b);
      expect(validateMindMap(r1.map), isEmpty, reason: 'seed $seed');
      expect(const MindMapCodec().encode(r1.map), const MindMapCodec().encode(r2.map), reason: 'seed $seed: same winner, same map');
      // Nothing edited on either side is lost: every node changed on one
      // side and not deleted on the other is in the merge with its text.
      for (final side in [a, b]) {
        for (final n in side.nodes.values) {
          final o = base.nodes[n.id];
          if (o != null && o.text == n.text) continue;
          expect(r1.map.contains(n.id), isTrue, reason: 'seed $seed node ${n.id}');
        }
      }
    }
  });
}
