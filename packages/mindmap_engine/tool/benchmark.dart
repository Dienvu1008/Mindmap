// Headless engine benchmarks: dart run tool/benchmark.dart
//
// For maps of 100, 500, 1 000 and 5 000 nodes: building, encoding and
// decoding, layout (each type), one node edit (command + apply), search,
// and undo of a bulk edit. Each figure is the median of several runs, in
// milliseconds, on the machine that runs it. Memory is the process RSS
// after building the largest map. Rendering and gestures are measured in
// mindmap_flutter (see docs/benchmarks.md).
import 'dart:io';
import 'dart:math';

import 'package:mindmap_engine/mindmap_engine.dart';

MindMap build(int n, int seed) {
  final rnd = Random(seed);
  var map = MindMap.create(title: 'Bench $n', ids: SequentialIdGenerator(prefix: 'r'));
  final b = EditBuilder(map);
  final ids = [map.rootId];
  final last = <String, String?>{};
  for (var i = 1; i < n; i++) {
    // Mostly bushy, sometimes deep: a realistic map.
    final parent = rnd.nextInt(4) == 0 ? ids.last : ids[rnd.nextInt(ids.length)];
    final id = 'n$i';
    final k = orderKeyBetween(last[parent], null);
    last[parent] = k;
    b.putNode(MindMapNode(id: id, parentId: parent, orderKey: k, text: 'Topic $i ${'word ' * rnd.nextInt(6)}'.trim(), notes: i % 7 == 0 ? 'Some notes for $i' : ''));
    ids.add(id);
  }
  return applyEdit(map, b.build('bench'));
}

double median(List<double> xs) {
  xs.sort();
  return xs[xs.length ~/ 2];
}

double time(void Function() f, {int runs = 7}) {
  f(); // warm up
  final out = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    f();
    out.add(sw.elapsedMicroseconds / 1000);
  }
  return median(out);
}

void main() {
  const codec = MindMapCodec();
  final rows = <List<String>>[];
  for (final n in [100, 500, 1000, 5000]) {
    final map = build(n, n);
    final text = codec.encode(map);
    final cmds = MindMapCommands(ids: SequentialIdGenerator(prefix: 'b'));
    final leaf = map.nodes.values.lastWhere((x) => !map.hasChildren(x.id)).id;
    final r = <String>[
      '$n',
      time(() => build(n, n)).toStringAsFixed(2),
      time(() => codec.encode(map)).toStringAsFixed(2),
      time(() => codec.decode(text)).toStringAsFixed(2),
      for (final t in [LayoutType.leftToRight, LayoutType.balanced, LayoutType.radial])
        time(() => computeLayout(map, config: map.layout.copyWith(type: t))).toStringAsFixed(2),
      time(() => applyEdit(map, cmds.setText(map, leaf, 'changed'))).toStringAsFixed(2),
      time(() => searchMindMap(map, 'word topic 9')).toStringAsFixed(2),
      time(() {
        final s = MindMapSession(map);
        s.apply(cmds.duplicate(s.map, [map.childrenOf(map.rootId).first.id]));
        s.undo();
      }).toStringAsFixed(2),
      '${(text.length / 1024).toStringAsFixed(0)} KB',
    ];
    rows.add(r);
  }
  const head = ['nodes', 'build', 'encode', 'decode', 'layout LTR', 'layout balanced', 'layout radial', 'edit', 'search', 'dup+undo branch', 'JSON size'];
  stdout.writeln('| ${head.join(' | ')} |');
  stdout.writeln('|${List.filled(head.length, '---').join('|')}|');
  for (final r in rows) {
    stdout.writeln('| ${r.join(' | ')} |');
  }
  stdout.writeln('\nRSS after the runs: ${(ProcessInfo.currentRss / (1024 * 1024)).toStringAsFixed(0)} MB '
      '(Dart ${Platform.version.split(' ').first}, ${Platform.operatingSystem}, ${Platform.numberOfProcessors} cores)');
}
