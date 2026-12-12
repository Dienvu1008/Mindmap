import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'support.dart';

Future<void> pumpEditor(WidgetTester tester, MindMapController c, Size size, {Future<ResourceReference?> Function()? pick}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: MindMapEditor(controller: c, onPickReference: pick))));
  await tester.pump();
}

void main() {
  testWidgets('wide: toolbar, outline, canvas, mini-map and properties side by side', (tester) async {
    final c = sampleController();
    await pumpEditor(tester, c, const Size(1400, 900));
    expect(find.byType(MindMapOutline), findsOneWidget);
    expect(find.byType(MindMapPropertiesPanel), findsOneWidget);
    expect(find.byType(MindMapMinimap), findsOneWidget);
    expect(find.text('Select a node to see its properties'), findsOneWidget);
    await tester.tap(find.byTooltip('Add child (Tab)'));
    await tester.pump();
    expect(c.map.childrenOf(c.map.rootId), hasLength(4));
    await tester.tap(find.byTooltip('Undo (Ctrl+Z)'));
    await tester.pump();
    expect(c.map.childrenOf(c.map.rootId), hasLength(3));
  });

  testWidgets('the outline selects and folds; the properties panel edits notes, style and tags', (tester) async {
    final c = sampleController();
    await pumpEditor(tester, c, const Size(1400, 900));
    await tester.tap(find.descendant(of: find.byType(MindMapOutline), matching: find.text('B1')));
    await tester.pump();
    expect(c.view.selected, {'B1'});
    Finder field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));
    await tester.enterText(field('notes-B1'), 'remember');
    // Leaving the field stores it (one undoable edit).
    await tester.tap(field('text-B1'));
    await tester.pump();
    expect(c.map.node('B1')!.notes, 'remember');
    await tester.enterText(field('text-B1'), 'Bee one');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(c.map.node('B1')!.text, 'Bee one');
    await tester.tap(find.text('Ellipse'));
    await tester.pump();
    expect(c.map.node('B1')!.style.shape, NodeShape.ellipse);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('mindmap-add-tag')), 200,
        scrollable: find.descendant(of: find.byType(MindMapPropertiesPanel), matching: find.byType(Scrollable)).first);
    await tester.enterText(find.byKey(const ValueKey('mindmap-add-tag')), 'urgent');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(c.map.node('B1')!.tags, ['urgent']);
    // Fold from the outline.
    // Rows in tree order: the root, then A (both have children).
    await tester.tap(find.descendant(of: find.byType(MindMapOutline), matching: find.byTooltip('Collapse')).at(1));
    await tester.pump();
    expect(c.view.collapsed, {'A'});
  });

  testWidgets('a host links its own items through the picker', (tester) async {
    final c = sampleController();
    await pumpEditor(tester, c, const Size(1400, 900), pick: () async => const ResourceReference(kind: 'task', id: 't-9', title: 'Pay rent'));
    c.select('C');
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Link an item'), 200,
        scrollable: find.descendant(of: find.byType(MindMapPropertiesPanel), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Link an item'));
    await tester.pumpAndSettle();
    expect(c.map.node('C')!.references.single.key, 'task:t-9');
    expect(find.text('Pay rent'), findsOneWidget);
  });

  testWidgets('narrow: a touch toolbar instead of side panels; properties in a sheet', (tester) async {
    final c = sampleController();
    await pumpEditor(tester, c, const Size(400, 800));
    expect(find.byType(MindMapOutline), findsNothing);
    expect(find.byType(MindMapPropertiesPanel), findsNothing);
    await tester.tapAt(nodeCenter(c, 'A'), kind: PointerDeviceKind.touch);
    await tester.pump();
    await tester.tap(find.byTooltip('Add sibling'));
    await tester.pump();
    expect(c.view.editingId, isNotNull);
    await tester.tap(find.byTooltip('Done'));
    await tester.pump();
    expect(c.view.editingId, isNull);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Properties'));
    await tester.pumpAndSettle();
    expect(find.byType(MindMapPropertiesPanel), findsOneWidget);
  });

  testWidgets('the wide search bar finds and selects', (tester) async {
    final c = sampleController();
    await pumpEditor(tester, c, const Size(1400, 900));
    await tester.tap(find.byTooltip('Search (Ctrl+F)'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('mindmap-search')), 'b1');
    await tester.pump();
    expect(c.view.selected, {'B1'});
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets('PNG, SVG and PDF export what is shown', (tester) async {
    final c = sampleController();
    await pumpCanvas(tester, c);
    c.run((m, cmd) => cmd.setText(m, 'A', 'Bản đồ <tư duy>'));
    await tester.pump();
    final png = await tester.runAsync(() => MindMapExport.png(c, pixelRatio: 1));
    expect(png!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final pdf = await tester.runAsync(() => MindMapExport.pdf(c, pixelRatio: 1));
    expect(latin1.decode(pdf!.sublist(0, 8)), '%PDF-1.4');
    final svg = MindMapExport.svg(c);
    expect(svg.content, contains('Bản đồ &lt;tư duy&gt;'));
    expect('<tspan'.allMatches(svg.content).length, greaterThanOrEqualTo(7));
  });
}
