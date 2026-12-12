import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

/// root ─ A (A1, A2) ─ B (B1) ─ C
MindMap sampleMap() {
  final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'x'));
  var m = MindMap.create(title: 'Sample', rootText: 'Root', id: 'map', ids: SequentialIdGenerator(prefix: 'root'));
  for (final (p, id) in [(m.rootId, 'A'), (m.rootId, 'B'), (m.rootId, 'C'), ('A', 'A1'), ('A', 'A2'), ('B', 'B1')]) {
    m = applyEdit(m, cmds.addChild(m, p, text: id, id: id));
  }
  return m;
}

MindMapController sampleController({bool readOnly = false}) =>
    MindMapController(map: sampleMap(), ids: SequentialIdGenerator(prefix: 'new'), readOnly: readOnly);

Future<void> pumpCanvas(WidgetTester tester, MindMapController c, {Size size = const Size(1000, 700)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: MindMapCanvas(controller: c))));
  await tester.pump();
}

/// The screen centre of node [id] (the canvas fills the window).
Offset nodeCenter(MindMapController c, String id) => c.toScreen(c.layout.boxes[id]!.rect.center);
