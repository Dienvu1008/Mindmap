import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'support.dart';

void main() {
  testWidgets('a small map opens fitted (all of it on screen, at most 100 %); every node is a semantics node', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    await tester.pump();
    expect(c.view.zoom, lessThanOrEqualTo(1));
    final b = c.layout.bounds;
    final tl = c.toScreen(Point2(b.left, b.top)), br = c.toScreen(Point2(b.right, b.bottom));
    expect(tl.dx, greaterThanOrEqualTo(0));
    expect(tl.dy, greaterThanOrEqualTo(0));
    expect(br.dx, lessThanOrEqualTo(1000));
    expect(br.dy, lessThanOrEqualTo(700));
    // Centred: the margins on both sides are equal.
    expect(tl.dx, closeTo(1000 - br.dx, 1));
    for (final t in ['Root', 'A', 'A1', 'B1', 'C']) {
      expect(find.bySemanticsLabel(t), findsOneWidget);
    }
  });

  testWidgets('a mouse click selects; Ctrl+click adds; a click on the canvas clears', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    await tester.tapAt(nodeCenter(c, 'A'), kind: PointerDeviceKind.mouse);
    expect(c.view.selected, {'A'});
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tapAt(nodeCenter(c, 'B'), kind: PointerDeviceKind.mouse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(c.view.selected, {'A', 'B'});
    await tester.tapAt(const Offset(5, 5), kind: PointerDeviceKind.mouse);
    expect(c.view.selected, isEmpty);
  });

  testWidgets('double-click edits inline; Enter stores, Escape cancels', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final at = nodeCenter(c, 'A');
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(c.view.editingId, 'A');
    final field = find.byKey(const ValueKey('mindmap-inline-editor'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'Alpha');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.map.node('A')!.text, 'Alpha');
    expect(c.view.editingId, isNull);

    c.beginEdit('B');
    await tester.pump();
    await tester.enterText(field, 'discard me');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(c.map.node('B')!.text, 'B');
  });

  testWidgets('a tap inside the inline editor keeps editing (it places the caret)', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    c.beginEdit('A');
    await tester.pump();
    await tester.pump();
    final field = find.byKey(const ValueKey('mindmap-inline-editor'));
    await tester.enterText(field, 'Alpha');
    await tester.tapAt(tester.getCenter(field), kind: PointerDeviceKind.touch);
    await tester.pump();
    expect(c.view.editingId, 'A');
    expect(c.map.node('A')!.text, 'A', reason: 'not stored yet');
    // A tap outside, on the canvas, stores it.
    await tester.tapAt(const Offset(5, 5), kind: PointerDeviceKind.touch);
    await tester.pump();
    expect(c.view.editingId, isNull);
    expect(c.map.node('A')!.text, 'Alpha');
  });

  testWidgets('Shift+Enter in the editor is a new line', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    c.beginEdit('C');
    await tester.pump();
    await tester.pump();
    final field = find.byKey(const ValueKey('mindmap-inline-editor'));
    await tester.enterText(field, 'one');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(c.view.editingId, 'C', reason: 'still editing');
  });

  testWidgets('keyboard: Tab child, Enter sibling, Shift+Tab promote, Delete, Ctrl+Z, F2, arrows, Space', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    await tester.tapAt(nodeCenter(c, 'A1'), kind: PointerDeviceKind.mouse);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final child = c.primaryId!;
    expect(c.map.node(child)!.parentId, 'A1');
    expect(c.view.editingId, child);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // stores the empty text, ends editing
    await tester.pump();
    expect(c.view.editingId, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // a sibling
    await tester.pump();
    expect(c.map.childrenOf('A1'), hasLength(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape); // leaves the editor
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(c.map.node(c.primaryId!)!.parentId, 'A', reason: 'promoted');
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(c.map.childrenOf('A1'), hasLength(1));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(c.map.childrenOf('A').length, 3, reason: 'the delete was undone');
    c.select('A');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(c.view.collapsed, {'A'});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(c.primaryId, 'B');
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pump();
    expect(c.view.editingId, 'B');
  });

  testWidgets('typing on a selected node starts editing with that letter', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    c.select('C');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    await tester.pump();
    expect(c.view.editingId, 'C');
    final field = tester.widget<TextField>(find.byKey(const ValueKey('mindmap-inline-editor')));
    expect(field.controller!.text, 'q');
  });

  testWidgets('dragging a node with the mouse onto another moves it under that one', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final g = await tester.startGesture(nodeCenter(c, 'C'), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(10, 0));
    await tester.pump();
    await g.moveTo(nodeCenter(c, 'B1'));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(c.map.node('C')!.parentId, 'B1');
    c.undo();
    expect(c.map.node('C')!.parentId, c.map.rootId);
  });

  testWidgets('dropping on the upper edge of a node puts the dragged one before it', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final b = c.layout.boxes['A']!.rect;
    final g = await tester.startGesture(nodeCenter(c, 'C'), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(0, 10));
    await g.moveTo(c.toScreen(Point2(b.center.x, b.top + 2)));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect([for (final n in c.map.childrenOf(c.map.rootId)) n.id], ['C', 'A', 'B']);
  });

  testWidgets('a node cannot be dropped into its own branch', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final g = await tester.startGesture(nodeCenter(c, 'A'), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(10, 0));
    await g.moveTo(nodeCenter(c, 'A1'));
    await g.up();
    await tester.pump();
    expect(c.map.node('A')!.parentId, c.map.rootId);
  });

  testWidgets('dragging the empty canvas pans; the wheel zooms at the cursor', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final before = nodeCenter(c, 'A');
    await tester.dragFrom(const Offset(20, 650), const Offset(100, -50), kind: PointerDeviceKind.mouse);
    await tester.pump();
    final after = nodeCenter(c, 'A');
    expect(after.dx - before.dx, closeTo(100, 1));
    expect(after.dy - before.dy, closeTo(-50, 1));

    final at = nodeCenter(c, 'B');
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -200)));
    await tester.pump();
    expect(c.view.zoom, greaterThan(1));
    expect(nodeCenter(c, 'B').dx, closeTo(at.dx, 1), reason: 'the node under the cursor stays');
    // Hit testing still finds nodes after pan and zoom.
    await tester.tapAt(nodeCenter(c, 'B1'), kind: PointerDeviceKind.mouse);
    expect(c.view.selected, {'B1'});
  });

  testWidgets('touch: dragging pans and never moves a node; pinch zooms', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final before = nodeCenter(c, 'C');
    await tester.dragFrom(before, const Offset(80, 0), kind: PointerDeviceKind.touch);
    await tester.pump();
    expect(c.map.node('C')!.parentId, c.map.rootId);
    expect(nodeCenter(c, 'C').dx - before.dx, closeTo(80, 1));

    final z = c.view.zoom;
    final a = await tester.startGesture(const Offset(400, 350), pointer: 7, kind: PointerDeviceKind.touch);
    final b = await tester.startGesture(const Offset(600, 350), pointer: 8, kind: PointerDeviceKind.touch);
    await a.moveTo(const Offset(300, 350));
    await b.moveTo(const Offset(700, 350));
    await tester.pump();
    await a.up();
    await b.up();
    expect(c.view.zoom, closeTo(z * 2, 0.01));
  });

  testWidgets('touch: a long press opens the menu; long press and drag moves a node', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    final g = await tester.startGesture(nodeCenter(c, 'B1'), kind: PointerDeviceKind.touch);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('Add child'), findsOneWidget);
    await tester.tap(find.text('Add child'));
    await tester.pumpAndSettle();
    expect(c.map.childrenOf('B1'), hasLength(1));
    c.endEdit();
    await tester.pump();

    final d = await tester.startGesture(nodeCenter(c, 'C'), kind: PointerDeviceKind.touch);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await d.moveBy(const Offset(0, 30));
    await tester.pump();
    await d.moveTo(nodeCenter(c, 'A'));
    await tester.pump();
    await d.up();
    await tester.pump();
    expect(c.map.node('C')!.parentId, 'A');
  });

  testWidgets('right-click opens the menu of the node', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    await tester.tapAt(nodeCenter(c, 'A'), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsOneWidget);
    expect(c.view.selected, {'A'});
    await tester.tap(find.text('Collapse'));
    await tester.pumpAndSettle();
    expect(c.view.collapsed, {'A'});
    // Its badge expands it again.
    final r = c.layout.boxes['A']!.rect;
    await tester.tapAt(c.toScreen(Point2(r.right + 11, r.center.y)), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(c.view.collapsed, isEmpty);
  });

  testWidgets('linking mode: the next tapped node becomes the other end', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    c.select('A2');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(c.linkingFrom, 'A2');
    await tester.tapAt(nodeCenter(c, 'C'), kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(c.map.relationships.values.single.sourceId, 'A2');
    expect(c.linkingFrom, isNull);
  });

  testWidgets('a large map renders and pans without errors', (tester) async {
    var m = MindMap.create(title: 'Big', ids: SequentialIdGenerator(prefix: 'b'));
    final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'n'));
    final branches = [for (var i = 0; i < 20; i++) BranchSpec(text: 'Branch $i', children: [for (var j = 0; j < 50; j++) BranchSpec(text: 'Leaf $i.$j')])];
    m = applyEdit(m, cmds.insertBranches(m, m.rootId, branches));
    final c = MindMapController(map: m, autoCollapseAbove: 1 << 30); // everything shown
    await pumpCanvas(tester, c);
    expect(c.layout.boxes, hasLength(1021));
    await tester.dragFrom(const Offset(10, 10), const Offset(-300, -300), kind: PointerDeviceKind.mouse);
    await tester.pump();
    c.fitToScreen();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
