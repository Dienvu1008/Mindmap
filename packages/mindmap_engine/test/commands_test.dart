import 'dart:math';

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('adding', () {
    test('a child goes last, or at an index', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addChild(s.map, 'A', text: 'A3'));
      expect(texts(m, 'A'), ['A1', 'A2', 'A3']);
      m = applyEdit(m, s.cmds.addChild(m, 'A', text: 'A0', index: 0));
      expect(texts(m, 'A'), ['A0', 'A1', 'A2', 'A3']);
      m = applyEdit(m, s.cmds.addChild(m, 'A', text: 'mid', index: 2));
      expect(texts(m, 'A'), ['A0', 'A1', 'mid', 'A2', 'A3']);
    });

    test('a sibling goes right after (or before) the node', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addSibling(s.map, 'A1', text: 'after A1'));
      expect(texts(m, 'A'), ['A1', 'after A1', 'A2']);
      m = applyEdit(m, s.cmds.addSibling(m, 'A1', text: 'before A1', before: true));
      expect(texts(m, 'A'), ['before A1', 'A1', 'after A1', 'A2']);
      expect(() => s.cmds.addSibling(m, m.rootId), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'root.sibling')));
    });

    test('an edit focuses the new node and undo focuses where it was made', () {
      final s = smallMap();
      final e = s.cmds.addChild(s.map, 'B', text: 'new', id: 'N');
      expect(e.focus, ['N']);
      expect(e.inverse.focus, ['B']);
    });

    test('an existing id or a missing parent is refused', () {
      final s = smallMap();
      expect(() => s.cmds.addChild(s.map, 'A', id: 'B'), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.addChild(s.map, 'nope'), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'node.missing')));
    });

    test('insertBranch adds a whole tree with new ids and its own links', () {
      final s = smallMap();
      final branch = BranchSpec(text: 'X', key: 'x', children: [
        BranchSpec(text: 'X1', key: 'x1'),
        BranchSpec(text: 'X2', children: [BranchSpec(text: 'X21', key: 'x21')]),
      ]);
      final e = s.cmds.insertBranches(s.map, 'C', [branch], relationships: [
        const BranchRelationshipSpec(sourceKey: 'x1', targetKey: 'x21'),
        const BranchRelationshipSpec(sourceKey: 'x', targetKey: 'A'),
      ]);
      final m = applyEdit(s.map, e, fullCheck: true);
      final x = m.childrenOf('C').single;
      expect(x.text, 'X');
      expect(texts(m, x.id), ['X1', 'X2']);
      expect(m.relationships, hasLength(2));
      expect(m.nodeCount, s.map.nodeCount + 4);
    });
  });

  group('changing', () {
    test('text, notes, tags, style, references and metadata', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setText(s.map, 'A', 'Alpha\nsecond line'));
      m = applyEdit(m, s.cmds.setNotes(m, 'A', 'notes'));
      m = applyEdit(m, s.cmds.setTags(m, 'A', [' b ', 'a', 'b', '']));
      m = applyEdit(m, s.cmds.updateStyle(m, ['A', 'B'], (st) => st.copyWith(backgroundColor: const ArgbColor(0xFFFF0000), icon: '⭐')));
      m = applyEdit(m, s.cmds.addReference(m, 'A', const ResourceReference(kind: 'task', id: 't1', title: 'Old')));
      m = applyEdit(m, s.cmds.addReference(m, 'A', const ResourceReference(kind: 'task', id: 't1', title: 'New')));
      m = applyEdit(m, s.cmds.setMetadata(m, 'A', 'x.audio', 'clip-1'));
      final a = m.node('A')!;
      expect(a.text, 'Alpha\nsecond line');
      expect(a.notes, 'notes');
      expect(a.tags, ['a', 'b']);
      expect(a.style.backgroundColor, const ArgbColor(0xFFFF0000));
      expect(m.node('B')!.style.icon, '⭐');
      expect(a.references.single.title, 'New');
      expect(a.metadata, {'x.audio': 'clip-1'});
      m = applyEdit(m, s.cmds.removeReference(m, 'A', 'task:t1'));
      m = applyEdit(m, s.cmds.setMetadata(m, 'A', 'x.audio', null));
      m = applyEdit(m, s.cmds.removeTag(m, ['A'], 'a'));
      expect(m.node('A')!.references, isEmpty);
      expect(m.node('A')!.metadata, isEmpty);
      expect(m.node('A')!.tags, ['b']);
    });

    test('limits are enforced', () {
      final s = smallMap();
      final small = MindMapCommands(limits: const MindMapLimits(maxTextLength: 5));
      expect(() => small.setText(s.map, 'A', '123456'), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.updateStyle(s.map, ['A'], (st) => st.copyWith(fontScale: 10)), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.setMetadata(s.map, 'A', 'bad key!', 'v'), throwsA(isA<EditRejected>()));
    });
  });

  group('deleting', () {
    test('a subtree goes with its relationships, and undo brings all back', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addRelationship(s.map, 'A1', 'B1', label: 'see'));
      final e = s.cmds.delete(m, ['A']);
      final after = applyEdit(m, e, fullCheck: true);
      expect(after.contains('A'), isFalse);
      expect(after.contains('A1'), isFalse);
      expect(after.relationships, isEmpty);
      expect(e.focus, ['B'], reason: 'the next sibling is selected');
      final back = applyEdit(after, e.inverse, fullCheck: true);
      expect(MindMapCodec().encode(back), MindMapCodec().encode(m));
    });

    test('keepChildren moves the children into the deleted node\'s place', () {
      final s = smallMap();
      final m = applyEdit(s.map, s.cmds.delete(s.map, ['A'], mode: DeleteMode.keepChildren), fullCheck: true);
      expect(texts(m, m.rootId), ['A1', 'A2', 'B', 'C']);
    });

    test('keepChildren of a node and its child keeps the grandchildren', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addChild(s.map, 'A1', text: 'A1a', id: 'A1a'));
      m = applyEdit(m, s.cmds.delete(m, ['A', 'A1'], mode: DeleteMode.keepChildren), fullCheck: true);
      expect(texts(m, m.rootId), ['A1a', 'A2', 'B', 'C']);
    });

    test('several nodes, one under another, delete once', () {
      final s = smallMap();
      final m = applyEdit(s.map, s.cmds.delete(s.map, ['A1', 'A', 'B1']), fullCheck: true);
      expect(texts(m, m.rootId), ['B', 'C']);
      expect(m.childrenOf('B'), isEmpty);
    });

    test('the root cannot be deleted', () {
      final s = smallMap();
      expect(() => s.cmds.delete(s.map, [s.map.rootId]), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'root.delete')));
    });
  });

  group('moving', () {
    test('to another branch, keeping its subtree and ids', () {
      final s = smallMap();
      final m = applyEdit(s.map, s.cmds.move(s.map, ['A'], parentId: 'C'), fullCheck: true);
      expect(m.node('A')!.parentId, 'C');
      expect(texts(m, 'A'), ['A1', 'A2']);
      expect(m.depthOf('A1'), 3);
    });

    test('never under itself or its descendants (no cycle)', () {
      final s = smallMap();
      expect(() => s.cmds.move(s.map, ['A'], parentId: 'A1'), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'move.cycle')));
      expect(() => s.cmds.move(s.map, ['A'], parentId: 'A'), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.move(s.map, [s.map.rootId], parentId: 'A'), throwsA(isA<EditRejected>()));
    });

    test('a hand-made cyclic edit is refused by applyEdit', () {
      final s = smallMap();
      final a = s.map.node('A')!;
      final bad = Edit(label: 'bad', changes: [NodeChange(a, a.copyWith(parentId: 'A1'))]);
      expect(() => applyEdit(s.map, bad), throwsA(isA<InvalidMindMapException>()));
    });

    test('reorder, promote and demote', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.reorder(s.map, 'C', -1));
      expect(texts(m, m.rootId), ['A', 'C', 'B']);
      m = applyEdit(m, s.cmds.reorder(m, 'A', 1));
      expect(texts(m, m.rootId), ['C', 'A', 'B']);
      expect(() => s.cmds.reorder(m, 'C', -1), throwsA(isA<EditRejected>()));
      m = applyEdit(m, s.cmds.promote(m, 'A1'));
      expect(texts(m, m.rootId), ['C', 'A', 'A1', 'B']);
      m = applyEdit(m, s.cmds.demote(m, 'A1'));
      expect(texts(m, 'A'), ['A2', 'A1']);
      expect(() => s.cmds.promote(m, 'C'), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'promote.top')));
      expect(() => s.cmds.demote(m, 'C'), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'demote.first')));
    });

    test('reordering changes only the moved node', () {
      final s = smallMap();
      final e = s.cmds.reorder(s.map, 'C', -2);
      expect(e.touchedNodeIds, {'C'});
    });

    test('several nodes move together, in tree order', () {
      final s = smallMap();
      final m = applyEdit(s.map, s.cmds.move(s.map, ['B1', 'A2'], parentId: 'C', index: 0), fullCheck: true);
      expect(texts(m, 'C'), ['A2', 'B1']);
    });
  });

  group('duplicating', () {
    test('a branch with new ids, after the original, with inner links', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addRelationship(s.map, 'A1', 'A2'));
      m = applyEdit(m, s.cmds.addRelationship(m, 'A1', 'B1'));
      final e = s.cmds.duplicate(m, ['A']);
      final d = applyEdit(m, e, fullCheck: true);
      expect(texts(d, d.rootId), ['A', 'A', 'B', 'C']);
      final copy = d.childrenOf(d.rootId)[1];
      expect(copy.id, isNot('A'));
      expect(texts(d, copy.id), ['A1', 'A2']);
      expect(d.relationships, hasLength(3), reason: 'only the link inside the branch is copied');
    });

    test('a single node without its children', () {
      final s = smallMap();
      final d = applyEdit(s.map, s.cmds.duplicate(s.map, ['A'], withSubtree: false));
      expect(d.childrenOf(d.childrenOf(d.rootId)[1].id), isEmpty);
    });
  });

  group('relationships', () {
    test('across branches; never to itself; no exact duplicates', () {
      final s = smallMap();
      final m = applyEdit(s.map, s.cmds.addRelationship(s.map, 'A2', 'B1', type: 'depends-on', label: 'needs'));
      final r = m.relationships.values.single;
      expect((r.sourceId, r.targetId, r.type, r.label), ('A2', 'B1', 'depends-on', 'needs'));
      expect(() => s.cmds.addRelationship(m, 'A2', 'A2'), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.addRelationship(m, 'A2', 'B1', type: 'depends-on'), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.addRelationship(m, 'A2', 'B1', type: 'Bad Type'), throwsA(isA<EditRejected>()));
      final m2 = applyEdit(m, s.cmds.updateRelationship(m, r.id, label: 'uses', reverse: true));
      final r2 = m2.relationships[r.id]!;
      expect((r2.sourceId, r2.targetId, r2.label), ('B1', 'A2', 'uses'));
      expect(applyEdit(m2, s.cmds.removeRelationship(m2, r.id)).relationships, isEmpty);
    });
  });

  group('map properties', () {
    test('title, layout and theme are edits too', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setTitle(s.map, '  New title '));
      m = applyEdit(m, s.cmds.setLayout(m, m.layout.copyWith(type: LayoutType.radial)));
      m = applyEdit(m, s.cmds.setTheme(m, MindMapTheme.dark));
      expect(m.title, 'New title');
      expect(m.layout.type, LayoutType.radial);
      expect(m.theme.name, 'dark');
      expect(() => s.cmds.setTitle(m, '   '), throwsA(isA<EditRejected>()));
      expect(() => s.cmds.setTitle(m, 'New title'), throwsA(isA<EditRejected>().having((e) => e.code, 'code', 'map.none')));
    });
  });

  group('applyEdit', () {
    test('an edit made against another value is a conflict and changes nothing', () {
      final s = smallMap();
      final e = s.cmds.setText(s.map, 'A', 'one');
      final changed = applyEdit(s.map, s.cmds.setText(s.map, 'A', 'two'));
      expect(() => applyEdit(changed, e), throwsA(isA<EditConflict>()));
      expect(changed.node('A')!.text, 'two');
    });
  });

  group('session (undo and redo)', () {
    test('undo restores exactly, redo reapplies, a new edit clears redo', () {
      final s = smallMap();
      final session = MindMapSession(s.map);
      final changes = <SessionChangeKind>[];
      session.addListener((c) => changes.add(c.kind));
      session.apply(s.cmds.addChild(session.map, 'A', text: 'x'));
      session.apply(s.cmds.setText(session.map, 'B', 'Bee'));
      expect(session.history.undoLabel, 'setText');
      expect(session.undo(), isTrue);
      expect(session.map.node('B')!.text, 'B');
      expect(session.undo(), isTrue);
      expect(MindMapCodec().encode(session.map), MindMapCodec().encode(s.map));
      expect(session.undo(), isFalse);
      expect(session.redo(), isTrue);
      expect(texts(session.map, 'A'), ['A1', 'A2', 'x']);
      session.apply(s.cmds.setText(session.map, 'C', 'Sea'));
      expect(session.history.canRedo, isFalse);
      expect(changes, [SessionChangeKind.apply, SessionChangeKind.apply, SessionChangeKind.undo, SessionChangeKind.undo, SessionChangeKind.redo, SessionChangeKind.apply]);
    });

    test('the history keeps at most its limit', () {
      final s = smallMap();
      final session = MindMapSession(s.map, history: EditHistory(limit: 3));
      for (var i = 0; i < 5; i++) {
        session.apply(s.cmds.setText(session.map, 'A', 't$i'));
      }
      expect(session.history.undoDepth, 3);
    });

    test('a clock stamps updatedAt', () {
      final s = smallMap();
      final t = DateTime.utc(2026, 12, 1, 10);
      final session = MindMapSession(s.map, clock: () => t);
      session.apply(s.cmds.setText(session.map, 'A', 'x'));
      expect(session.map.updatedAt, t);
    });
  });

  test('property: random commands keep the map valid; undoing all gives the start back', () {
    for (var seed = 1; seed <= 25; seed++) {
      final rnd = Random(seed);
      final start = randomMap(40, seed: seed, relationships: 5);
      final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'p${seed}_'));
      final session = MindMapSession(start);
      String pick() {
        final ids = session.map.nodes.keys.toList()..sort();
        return ids[rnd.nextInt(ids.length)];
      }

      for (var step = 0; step < 60; step++) {
        final m = session.map;
        try {
          final e = switch (rnd.nextInt(12)) {
            0 => cmds.addChild(m, pick(), text: 'n$step'),
            1 => cmds.addSibling(m, pick(), text: 's$step'),
            2 => cmds.setText(m, pick(), 't$step'),
            3 => cmds.delete(m, [pick()]),
            4 => cmds.delete(m, [pick(), pick()], mode: DeleteMode.keepChildren),
            5 => cmds.move(m, [pick()], parentId: pick(), index: rnd.nextInt(4)),
            6 => cmds.promote(m, pick()),
            7 => cmds.demote(m, pick()),
            8 => cmds.duplicate(m, [pick()]),
            9 => cmds.addRelationship(m, pick(), pick()),
            10 => cmds.reorder(m, pick(), rnd.nextBool() ? 1 : -1),
            _ => cmds.move(m, [pick(), pick()], parentId: pick()),
          };
          session.apply(e);
        } on EditRejected {
          // a command that does not fit the picked nodes
        }
        expect(validateMindMap(session.map), isEmpty, reason: 'seed $seed step $step');
      }
      final end = MindMapCodec().encode(session.map);
      while (session.undo()) {}
      expect(MindMapCodec().encode(session.map), MindMapCodec().encode(start), reason: 'seed $seed');
      while (session.redo()) {}
      expect(MindMapCodec().encode(session.map), end, reason: 'seed $seed');
    }
  });
}
