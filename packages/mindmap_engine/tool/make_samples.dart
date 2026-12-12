// Writes the sample files used by the device checklist:
//   dart run tool/make_samples.dart ../../docs/samples
// large.md (1 000 nodes, Markdown outline), large-5000.mindmap.json (native).
import 'dart:io';

import 'package:mindmap_engine/mindmap_engine.dart';

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? 'samples' : args.first)..createSync(recursive: true);
  BranchSpec branch(String name, int fan, int depth) => BranchSpec(
        text: name,
        children: depth == 0 ? const [] : [for (var i = 1; i <= fan; i++) branch('$name.$i', fan, depth - 1)],
      );
  // The root, 10 topics and 10 x 99 ideas: 1 001 nodes.
  final thousand = BranchSpec(text: 'Large map', children: [
    for (var i = 1; i <= 10; i++) BranchSpec(text: 'Topic $i', children: [for (var j = 1; j <= 99; j++) BranchSpec(text: 'Idea $i.$j')]),
  ]);
  final (m1, _) = mindMapFromBranch(thousand, title: 'Large map (1 000 nodes)', ids: SequentialIdGenerator(prefix: 'n'));
  File('${dir.path}/large.md').writeAsStringSync(const MarkdownOutlineFormat().export(m1).content);
  // 12 branches of 1 + 7 + 49 + 343 = 400 nodes, one of 1 + 198, and the
  // root: 5 000 nodes.
  final (m5, _) = mindMapFromBranch(
    BranchSpec(text: '5 000 nodes', children: [
      for (var i = 1; i <= 12; i++) branch('B$i', 7, 3),
      BranchSpec(text: 'Extra', children: [for (var j = 1; j <= 198; j++) BranchSpec(text: 'Extra $j')]),
    ]),
    title: '5 000 nodes',
    ids: SequentialIdGenerator(prefix: 'n'),
  );
  File('${dir.path}/large-5000.mindmap.json').writeAsStringSync(const MindMapCodec().encode(m5));
  stdout.writeln('large.md: ${m1.nodeCount} nodes; large-5000.mindmap.json: ${m5.nodeCount} nodes');
}
