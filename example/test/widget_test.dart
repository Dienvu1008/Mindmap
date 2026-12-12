import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_example/main.dart';
import 'package:mindmap_example/store.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

void main() {
  testWidgets('the list opens a stored map in the editor and edits autosave', (tester) async {
    final dir = Directory.systemTemp.createTempSync('mindmap_app');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = MapStore(dir);
    final map = MindMap.create(title: 'Holiday', now: DateTime.utc(2026));
    await tester.runAsync(() => store.save(map));
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MindMapApp(store: store, exportDir: dir));
    // The list is read from disk (real I/O): wait for it, pumping between.
    for (var i = 0; i < 20 && find.text('Holiday').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(find.text('Holiday'), findsOneWidget);
    await tester.tap(find.text('Holiday'));
    await tester.pumpAndSettle();
    expect(find.byType(MindMapEditor), findsOneWidget);
    await tester.tap(find.byTooltip('Add child (Tab)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700)); // the autosave delay
    // The save does real file I/O: let it run, and pump its continuations.
    var nodes = 1;
    for (var i = 0; i < 30 && (nodes != 2 || find.text('Saved').evaluate().isEmpty); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      final stored = await tester.runAsync(() => MapStore(dir).list());
      nodes = stored!.maps.single.map.nodeCount;
    }
    expect(nodes, 2);
    expect(find.text('Saved'), findsOneWidget);
  });
}
