// Headless rendering benchmark (flutter_test, software rendering, test font):
//   flutter test benchmark/render_benchmark_test.dart
// For 100, 500, 1 000 and 5 000 nodes: the first frame (measure all text,
// lay out, paint), a pan frame, a zoom-out frame (more nodes on screen),
// and an edit (command, layout, frame). The numbers compare sizes and
// changes on one machine; frame times on devices are in the checklist.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

MindMap build(int n) {
  var m = MindMap.create(title: 'Bench $n', ids: SequentialIdGenerator(prefix: 'r'));
  final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'n'));
  final tops = (n / 50).ceil().clamp(1, 100);
  // The root, the tops, and n - 1 - tops ideas spread over the tops.
  final ideas = n - 1 - tops;
  final branches = [
    for (var i = 0; i < tops; i++)
      BranchSpec(text: 'Branch $i', children: [
        for (var j = 0; j < ideas ~/ tops + (i < ideas % tops ? 1 : 0); j++) BranchSpec(text: 'Idea $i.$j with some words'),
      ]),
  ];
  return applyEdit(m, cmds.insertBranches(m, m.rootId, branches));
}

void main() {
  final rows = <String>[];
  tearDownAll(() {
    // ignore: avoid_print
    print('\n| nodes | first frame ms | pan frame ms | zoomed-out frame ms | edit + frame ms |\n|---|---|---|---|---|\n${rows.join('\n')}');
  });

  for (final n in [100, 500, 1000, 5000]) {
    testWidgets('render $n nodes', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Every node shown (no folding on open), so sizes compare.
      final c = MindMapController(map: build(n), ids: SequentialIdGenerator(prefix: 'e'), autoCollapseAbove: 1 << 30);
      final sw = Stopwatch()..start();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: MindMapCanvas(controller: c))));
      await tester.pump();
      final first = sw.elapsedMicroseconds / 1000;

      sw.reset();
      final g = await tester.startGesture(const Offset(10, 10), kind: PointerDeviceKind.mouse);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-20, -10));
        await tester.pump();
      }
      await g.up();
      final pan = sw.elapsedMicroseconds / 1000 / 10;

      c.fitToScreen();
      sw.reset();
      await tester.pump();
      final zoomed = sw.elapsedMicroseconds / 1000;

      final leaf = c.map.nodes.values.lastWhere((x) => !c.map.hasChildren(x.id)).id;
      sw.reset();
      c.run((m, cmd) => cmd.setText(m, leaf, 'Changed text'));
      await tester.pump();
      final edit = sw.elapsedMicroseconds / 1000;

      expect(c.layout.boxes.length, c.map.nodeCount);
      rows.add('| ${c.map.nodeCount} | ${first.toStringAsFixed(1)} | ${pan.toStringAsFixed(1)} | ${zoomed.toStringAsFixed(1)} | ${edit.toStringAsFixed(1)} |');
    });
  }
}
