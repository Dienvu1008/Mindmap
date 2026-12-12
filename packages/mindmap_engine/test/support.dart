import 'dart:math';

import 'package:mindmap_engine/mindmap_engine.dart';

/// A map of [n] nodes with a random shape (seeded, so reproducible).
/// [maxChildren] bounds the fan-out; [deep] makes long chains likely.
MindMap randomMap(int n, {int seed = 1, int maxChildren = 6, bool deep = false, int relationships = 0}) {
  final rnd = Random(seed);
  final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 's${seed}_'));
  var map = MindMap.create(title: 'Random $seed', ids: SequentialIdGenerator(prefix: 'r${seed}_'));
  final ids = [map.rootId];
  final kids = <String, int>{map.rootId: 0};
  final b = EditBuilder(map);
  final gen = SequentialIdGenerator(prefix: 'g${seed}_');
  final lastKey = <String, String?>{};
  for (var i = 1; i < n; i++) {
    String parent;
    if (deep && rnd.nextInt(3) > 0) {
      parent = ids.last;
    } else {
      do {
        parent = ids[rnd.nextInt(ids.length)];
      } while ((kids[parent] ?? 0) >= maxChildren && ids.length > 1 && rnd.nextInt(20) > 0);
    }
    final id = gen.newId();
    final key = orderKeyBetween(lastKey[parent], null);
    lastKey[parent] = key;
    b.putNode(MindMapNode(id: id, parentId: parent, orderKey: key, text: 'Node $i ${'x' * rnd.nextInt(30)}'));
    ids.add(id);
    kids[parent] = (kids[parent] ?? 0) + 1;
    kids[id] = 0;
  }
  map = applyEdit(map, b.build('seed'), fullCheck: true);
  for (var i = 0; i < relationships; i++) {
    final s = ids[rnd.nextInt(ids.length)], t = ids[rnd.nextInt(ids.length)];
    if (s == t) continue;
    try {
      map = applyEdit(map, cmds.addRelationship(map, s, t, label: 'r$i'));
    } on EditRejected {
      // a duplicate; skip
    }
  }
  return map;
}

/// A chain [depth] levels deep under the root.
/// Not checked against the limits, so tests can build one too deep.
MindMap chainMap(int depth) {
  final map = MindMap.create(title: 'Chain', ids: SequentialIdGenerator(prefix: 'c'));
  final nodes = Map.of(map.nodes);
  var parent = map.rootId;
  for (var i = 0; i < depth; i++) {
    final id = 'd$i';
    nodes[id] = MindMapNode(id: id, parentId: parent, orderKey: firstOrderKey, text: 'Level ${i + 1}');
    parent = id;
  }
  return map.copyWith(nodes: nodes);
}

/// root
/// ├─ A
/// │  ├─ A1
/// │  └─ A2
/// ├─ B
/// │  └─ B1
/// └─ C
({MindMap map, MindMapCommands cmds}) smallMap() {
  final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'x'));
  var map = MindMap.create(title: 'Small', rootText: 'Root', id: 'map1', ids: SequentialIdGenerator(prefix: 'root'));
  map = applyEdit(map, cmds.addChild(map, map.rootId, text: 'A', id: 'A'));
  map = applyEdit(map, cmds.addChild(map, map.rootId, text: 'B', id: 'B'));
  map = applyEdit(map, cmds.addChild(map, map.rootId, text: 'C', id: 'C'));
  map = applyEdit(map, cmds.addChild(map, 'A', text: 'A1', id: 'A1'));
  map = applyEdit(map, cmds.addChild(map, 'A', text: 'A2', id: 'A2'));
  map = applyEdit(map, cmds.addChild(map, 'B', text: 'B1', id: 'B1'));
  return (map: map, cmds: cmds);
}

List<String> texts(MindMap map, String parent) => [for (final c in map.childrenOf(parent)) c.text];
