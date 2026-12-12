import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_example/main.dart';
import 'package:mindmap_example/store.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('mindmap_store'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('save and reopen; a damaged or newer file is listed as unreadable and left as it is', () async {
    final store = MapStore(dir);
    final m = MindMap.create(title: 'Trip', now: DateTime.utc(2026));
    await store.save(m);
    File('${dir.path}/broken.mindmap.json').writeAsStringSync('{"format":"lifeflow-mindmap","formatVersion":99}');
    final r = await store.list();
    expect(r.maps.single.map.title, 'Trip');
    expect(r.unreadable, ['broken.mindmap.json']);
    expect(File('${dir.path}/broken.mindmap.json').readAsStringSync(), contains('99'));
    await store.saveView(m.id, MindMapViewState(zoom: 2, collapsed: {'x'}));
    final again = MapStore(dir);
    await again.list();
    expect(again.loadView(m.id)!.zoom, 2);
    await again.trash(m.id);
    expect((await again.list()).maps, isEmpty);
    expect(File('${dir.path}/trash/${m.id}.mindmap.json').existsSync(), isTrue);
  });

  test('import recognises each format', () {
    expect(importAny('# Root\n- a').map.nodeCount, 2);
    expect(importAny('<opml version="2.0"><body><outline text="x"/></body></opml>').map.root.text, 'x');
    expect(importAny('<map><node TEXT="r"/></map>').map.root.text, 'r');
    final json = const MindMapCodec().encode(MindMap.create(title: 'J'));
    expect(importAny(json).map.title, 'J');
  });
}
