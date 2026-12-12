import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'support.dart';

void main() {
  test('adding a child selects it and starts editing; the edit is undoable', () {
    final c = sampleController();
    final saved = <SessionChange>[];
    c.addEditListener(saved.add);
    c.select('A');
    c.addChild();
    final id = c.primaryId!;
    expect(c.map.node(id)!.parentId, 'A');
    expect(c.view.editingId, id);
    c.endEdit(text: 'New idea');
    expect(c.map.node(id)!.text, 'New idea');
    expect(saved, hasLength(2));
    c.undo();
    expect(c.map.node(id)!.text, '');
    c.undo();
    expect(c.map.contains(id), isFalse);
    expect(c.view.selected, {'A'}, reason: 'undo selects where the node was added');
    c.redo();
    expect(c.map.contains(id), isTrue);
  });

  test('a sibling of the root is a child; delete never removes the root', () {
    final c = sampleController();
    c.select(c.map.rootId);
    c.addSibling();
    expect(c.map.node(c.primaryId!)!.parentId, c.map.rootId);
    c.select(c.map.rootId);
    c.deleteSelected();
    expect(c.map.contains(c.map.rootId), isTrue);
  });

  test('deleting selects the next sibling; keepChildren keeps them', () {
    final c = sampleController();
    c.select('A');
    c.deleteSelected(mode: DeleteMode.keepChildren);
    expect([for (final n in c.map.childrenOf(c.map.rootId)) n.id], ['A1', 'A2', 'B', 'C']);
    c.select('B');
    c.deleteSelected();
    expect(c.view.selected, {'C'});
  });

  test('a refused command is reported and changes nothing', () {
    final c = sampleController();
    c.select('A');
    c.promoteSelected();
    expect(c.lastRejection?.code, 'promote.top');
    expect(c.history.canUndo, isFalse);
  });

  test('read-only refuses every edit', () {
    final c = sampleController(readOnly: true);
    c.select('A');
    c.addChild();
    c.deleteSelected();
    c.beginEdit('A');
    expect(c.map.nodeCount, 7);
    expect(c.view.editingId, isNull);
  });

  test('collapsing hides a branch and moves the selection to it; reveal expands', () {
    final c = sampleController();
    c.select('A1');
    c.setCollapsed('A', true);
    expect(c.layout.boxes.containsKey('A1'), isFalse);
    expect(c.view.selected, {'A'});
    c.reveal('A1');
    expect(c.layout.boxes.containsKey('A1'), isTrue);
    c.collapseToDepth(1);
    expect(c.view.collapsed, {'A', 'B'});
    c.expandAll();
    expect(c.view.collapsed, isEmpty);
  });

  test('a new node inside a collapsed branch opens it', () {
    final c = sampleController();
    c.setCollapsed('A', true);
    c.run((m, cmd) => cmd.addChild(m, 'A', text: 'x'));
    expect(c.view.collapsed, isEmpty);
  });

  test('focus shows one branch', () {
    final c = sampleController();
    c.focusBranch('A');
    expect(c.layout.boxes.keys.toSet(), {'A', 'A1', 'A2'});
    c.focusBranch(null);
    expect(c.layout.boxes, hasLength(7));
  });

  test('search finds, reveals and walks through hits', () {
    final c = sampleController();
    c.viewportSize = const Size(800, 600);
    c.run((m, cmd) => cmd.setNotes(m, 'B1', 'about A'));
    c.setCollapsed('A', true);
    c.search('a');
    expect(c.searchHits.map((h) => h.nodeId), ['A', 'A1', 'A2', 'B1']);
    c.nextHit();
    expect(c.view.selected, {'A1'});
    expect(c.view.collapsed, isEmpty, reason: 'the hit was revealed');
    c.nextHit(-2);
    expect(c.view.selected, {'B1'});
    c.clearSearch();
    expect(c.highlighted, isEmpty);
  });

  test('zooming keeps the point under the cursor still; fit shows everything', () {
    final c = sampleController();
    c.viewportSize = const Size(800, 600);
    const focal = Offset(300, 200);
    final before = c.toMap(focal);
    c.zoomAt(focal, 1.7);
    expect(c.view.zoom, closeTo(1.7, 1e-9));
    final after = c.toMap(focal);
    expect(after.x, closeTo(before.x, 1e-9));
    expect(after.y, closeTo(before.y, 1e-9));
    c.fitToScreen();
    final b = c.layout.bounds;
    final tl = c.toScreen(Point2(b.left, b.top)), br = c.toScreen(Point2(b.right, b.bottom));
    expect(tl.dx, greaterThanOrEqualTo(0));
    expect(br.dx, lessThanOrEqualTo(800));
    expect(tl.dy, greaterThanOrEqualTo(0));
    expect(br.dy, lessThanOrEqualTo(600));
  });

  test('arrow keys follow the layout', () {
    final c = sampleController();
    c.viewportSize = const Size(800, 600);
    c.select(c.map.rootId);
    c.navigate(NavDirection.right);
    expect(c.primaryId, 'B', reason: 'the middle child');
    c.navigate(NavDirection.up);
    expect(c.primaryId, 'A');
    c.navigate(NavDirection.right);
    expect(c.map.node(c.primaryId!)!.parentId, 'A');
    c.navigate(NavDirection.left);
    expect(c.primaryId, 'A');
  });

  test('linking two nodes makes a relationship', () {
    final c = sampleController();
    c.startLinking('A1');
    expect(c.linkingFrom, 'A1');
    expect(c.completeLinking('B1'), isTrue);
    expect(c.map.relationships.values.single.targetId, 'B1');
    c.startLinking('A1');
    expect(c.completeLinking('A1'), isFalse);
  });

  test('replacing the map clears the history and keeps what can be kept of the view', () {
    final c = sampleController();
    c.select('A');
    c.run((m, cmd) => cmd.setText(m, 'A', 'x'));
    final other = sampleMap();
    c.replaceMap(other);
    expect(c.history.canUndo, isFalse);
    expect(c.map.node('A')!.text, 'A');
    expect(c.view.selected, {'A'});
  });
}
