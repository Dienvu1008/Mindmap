import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('search', () {
    MindMap map() {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.setText(s.map, 'A1', 'Đặt vé máy bay'));
      m = applyEdit(m, s.cmds.setNotes(m, 'B1', 'remember the VISA'));
      m = applyEdit(m, s.cmds.setTags(m, 'A1', ['travel', 'todo']));
      m = applyEdit(m, s.cmds.setTags(m, 'B', ['travel']));
      return m;
    }

    test('text and notes, ignoring case and Vietnamese diacritics', () {
      final m = map();
      expect(searchMindMap(m, 'dat ve').map((h) => h.nodeId), ['A1']);
      expect(searchMindMap(m, 'MÁY').single.start, 7);
      expect(searchMindMap(m, 'visa').single.field, MatchField.notes);
      expect(searchMindMap(m, 'visa', options: const SearchOptions(inNotes: false)), isEmpty);
      expect(searchMindMap(m, 'dat', options: const SearchOptions(ignoreDiacritics: false)), isEmpty);
      expect(foldForSearch('İstanbul'), hasLength('İstanbul'.length));
    });

    test('filter by tags; hits in tree order', () {
      final m = map();
      expect(searchMindMap(m, '', options: const SearchOptions(tags: {'travel'})).map((h) => h.nodeId), ['A1', 'B']);
      expect(searchMindMap(m, '', options: const SearchOptions(tags: {'travel', 'todo'})).map((h) => h.nodeId), ['A1']);
      expect(tagCounts(m), {'todo': 1, 'travel': 2});
      expect(searchMindMap(m, 'trav', options: const SearchOptions(inTags: true)).map((h) => h.nodeId), ['A1', 'B']);
    });

    test('the folded ancestors of a hit are the ones to expand', () {
      final m = map();
      expect(ancestorsToExpand(m, 'A1', {'A', 'B'}), {'A'});
    });

    test('relationship diagnostics', () {
      final s = smallMap();
      var m = applyEdit(s.map, s.cmds.addRelationship(s.map, 'A', 'A1'));
      m = applyEdit(m, s.cmds.addRelationship(m, 'A2', 'B1'));
      final ds = diagnoseRelationships(m, collapsed: {'B'});
      expect(ds.map((d) => d.problem).toSet(), {RelationshipProblem.redundantWithTree, RelationshipProblem.hiddenEndpoint});
      final dangling = m.copyWith(relationships: {
        ...m.relationships,
        'zz': const MindMapRelationship(id: 'zz', sourceId: 'A', targetId: 'ghost'),
      });
      expect(diagnoseRelationships(dangling).last.problem, RelationshipProblem.danglingEndpoint);
    });
  });

  group('AI proposals', () {
    test('a proposal becomes one previewable edit; keys link new nodes', () {
      final s = smallMap();
      final p = MindMapProposal.parse('''```json
{"summary":"Expand A","operations":[
 {"op":"addBranch","parent":"A","branch":{"text":"Ideas","key":"ideas","children":[{"text":"One","key":"one"},{"text":"Two"}]}},
 {"op":"addRelationship","source":"\$one","target":"B1","label":"see"},
 {"op":"rename","node":"C","text":"Sea"},
 {"op":"addTag","node":"\$ideas","tag":"ai"}
]}
```''');
      expect(p.summary, 'Expand A');
      final preview = p.preview(s.map, s.cmds);
      expect(preview.summary.nodesAdded, 3);
      expect(preview.summary.relationshipsAdded, 1);
      expect(preview.summary.nodesChanged, 1);
      expect(preview.summary.isDestructive, isFalse);
      // Approval applies the edit to the map it was computed against.
      final after = applyEdit(s.map, preview.edit, fullCheck: true);
      final ideas = after.childrenOf('A').last;
      expect(ideas.text, 'Ideas');
      expect(ideas.tags, ['ai']);
      expect(texts(after, ideas.id), ['One', 'Two']);
      expect(after.relationships.values.single.targetId, 'B1');
      expect(after.node('C')!.text, 'Sea');
      expect(preview.edit.focus, [ideas.id]);
    });

    test('an edit computed against an older map is a conflict at approval', () {
      final s = smallMap();
      final preview = MindMapProposal.parse('{"operations":[{"op":"rename","node":"C","text":"Sea"}]}').preview(s.map, s.cmds);
      final changed = applyEdit(s.map, s.cmds.setText(s.map, 'C', 'changed meanwhile'));
      expect(() => applyEdit(changed, preview.edit), throwsA(isA<EditConflict>()));
    });

    test('a proposal with an unknown node, op or bad JSON is refused whole', () {
      final s = smallMap();
      expect(() => MindMapProposal.parse('no json'), throwsA(isA<ProposalException>()));
      expect(() => MindMapProposal.parse('{"operations":[{"op":"format-disk"}]}'), throwsA(isA<ProposalException>()));
      final p = MindMapProposal.parse('{"operations":[{"op":"rename","node":"C","text":"ok"},{"op":"rename","node":"ghost","text":"x"}]}');
      expect(() => p.preview(s.map, s.cmds), throwsA(isA<ProposalException>()));
      final cycle = MindMapProposal.parse('{"operations":[{"op":"move","node":"A","parent":"A1"}]}');
      expect(() => cycle.preview(s.map, s.cmds), throwsA(isA<ProposalException>()));
    });

    test('a delete is flagged as destructive', () {
      final s = smallMap();
      final p = MindMapProposal.parse('{"operations":[{"op":"delete","node":"A"}]}');
      expect(p.preview(s.map, s.cmds).summary.isDestructive, isTrue);
    });

    test('the context outline names ids and stops at its size', () {
      final s = smallMap();
      final o = mindMapContextOutline(s.map, fromId: 'A');
      expect(o, '[A] A\n  [A1] A1\n  [A2] A2\n');
      expect(mindMapContextOutline(randomMap(500), maxChars: 300), endsWith('left out)\n'));
    });
  });

  group('diff', () {
    test('diffMaps turns one revision into the other', () {
      final s = smallMap();
      var b = applyEdit(s.map, s.cmds.delete(s.map, ['A2']));
      b = applyEdit(b, s.cmds.move(b, ['C'], parentId: 'A'));
      b = applyEdit(b, s.cmds.setTitle(b, 'Renamed'));
      b = applyEdit(b, s.cmds.addRelationship(b, 'A1', 'B1'));
      final d = diffMaps(s.map, b);
      expect(MindMapCodec().encode(applyEdit(s.map, d, fullCheck: true)), MindMapCodec().encode(b));
      final sum = EditSummary.of(d);
      expect((sum.nodesRemoved, sum.nodesMoved, sum.relationshipsAdded, sum.propertiesChanged), (1, 1, 1, true));
      expect(diffMaps(b, b).isEmpty, isTrue);
    });
  });
}
