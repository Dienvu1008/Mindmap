import 'dart:math' as math;

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  const types = LayoutType.values;

  void expectNoOverlap(MindMapLayout l, String why) {
    final boxes = l.boxes.values.toList()..sort((a, b) => a.rect.left.compareTo(b.rect.left));
    // Sweep by x so large maps stay fast.
    for (var i = 0; i < boxes.length; i++) {
      for (var j = i + 1; j < boxes.length && boxes[j].rect.left < boxes[i].rect.right; j++) {
        expect(boxes[i].rect.overlaps(boxes[j].rect), isFalse, reason: '$why: ${boxes[i].id} ${boxes[i].rect} vs ${boxes[j].id} ${boxes[j].rect}');
      }
    }
  }

  test('every layout places every node, with the root at the origin, and no two boxes overlap', () {
    for (final t in types) {
      for (var seed = 1; seed <= 12; seed++) {
        final m = randomMap(150, seed: seed, maxChildren: seed.isEven ? 3 : 9);
        final l = computeLayout(m, config: m.layout.copyWith(type: t));
        expect(l.boxes, hasLength(m.nodeCount));
        expect(l.connectors, hasLength(m.nodeCount - 1));
        expectNoOverlap(l, '$t seed $seed');
        final root = l.boxes[m.rootId]!.rect;
        switch (t) {
          case LayoutType.radial:
            expect(root.center, Point2.zero);
          case LayoutType.topToBottom:
            expect(root.center.x.abs(), lessThan(1e-6));
            expect(root.top, 0);
          case LayoutType.rightToLeft:
            expect(root.center.y.abs(), lessThan(1e-6));
            expect(root.right, 0);
          case LayoutType.leftToRight || LayoutType.balanced:
            expect(root.center.y.abs(), lessThan(1e-6));
            expect(root.left, 0);
        }
      }
    }
  });

  test('deep chains lay out without overlap', () {
    final m = chainMap(200);
    for (final t in types) {
      final l = computeLayout(m, config: m.layout.copyWith(type: t));
      expectNoOverlap(l, '$t chain');
      expect(l.boxes, hasLength(201));
    }
  });

  test('equal input gives an equal layout', () {
    final m = randomMap(300, seed: 5);
    for (final t in types) {
      final a = computeLayout(m, config: m.layout.copyWith(type: t));
      final b = computeLayout(MindMapCodec().decode(MindMapCodec().encode(m)), config: m.layout.copyWith(type: t));
      for (final id in m.nodes.keys) {
        expect(a.boxes[id]!.rect, b.boxes[id]!.rect);
      }
    }
  });

  test('children follow the growth direction', () {
    final s = smallMap();
    final ltr = computeLayout(s.map, config: const LayoutConfiguration(type: LayoutType.leftToRight));
    final rtl = computeLayout(s.map, config: const LayoutConfiguration(type: LayoutType.rightToLeft));
    final ttb = computeLayout(s.map, config: const LayoutConfiguration(type: LayoutType.topToBottom));
    final root = s.map.rootId;
    expect(ltr.boxes['A']!.rect.left, greaterThan(ltr.boxes[root]!.rect.right));
    expect(rtl.boxes['A']!.rect.right, lessThan(rtl.boxes[root]!.rect.left));
    expect(ttb.boxes['A']!.rect.top, greaterThan(ttb.boxes[root]!.rect.bottom));
    // Siblings in order along the cross axis.
    expect(ltr.boxes['A']!.rect.top, lessThan(ltr.boxes['B']!.rect.top));
    expect(ttb.boxes['A']!.rect.left, lessThan(ttb.boxes['B']!.rect.left));
    // Connectors join facing sides.
    final c = ltr.connectors.firstWhere((c) => c.childId == 'A');
    expect(c.from, ltr.boxes[root]!.rect.centerRight);
    expect(c.to, ltr.boxes['A']!.rect.centerLeft);
  });

  test('balanced puts branches on both sides', () {
    final m = randomMap(60, seed: 3, maxChildren: 8);
    final l = computeLayout(m, config: const LayoutConfiguration(type: LayoutType.balanced));
    final root = l.boxes[m.rootId]!.rect;
    final tops = m.childrenOf(m.rootId);
    expect(tops.where((n) => l.boxes[n.id]!.rect.left > root.right), isNotEmpty);
    expect(tops.where((n) => l.boxes[n.id]!.rect.right < root.left), isNotEmpty);
  });

  test('radial puts each level on its ring', () {
    final m = randomMap(80, seed: 4);
    final l = computeLayout(m, config: const LayoutConfiguration(type: LayoutType.radial));
    final byDepth = <int, Set<int>>{};
    for (final b in l.boxes.values) {
      final c = b.rect.center;
      (byDepth[b.depth] ??= {}).add(math.sqrt(c.x * c.x + c.y * c.y).round());
    }
    for (final e in byDepth.entries) {
      expect(e.value, hasLength(1), reason: 'depth ${e.key}');
    }
  });

  test('collapsed branches are hidden and counted; focus lays out one branch', () {
    final s = smallMap();
    final l = computeLayout(s.map, collapsed: {'A'});
    expect(l.boxes.containsKey('A1'), isFalse);
    expect(l.boxes['A']!.hiddenDescendants, 2);
    final f = computeLayout(s.map, focusId: 'A');
    expect(f.boxes.keys.toSet(), {'A', 'A1', 'A2'});
    expect(f.rootId, 'A');
    expect(f.boxes['A']!.depth, 0);
  });

  test('connectorsIn finds exactly the lines whose box touches the area', () {
    for (final t in [LayoutType.leftToRight, LayoutType.radial]) {
      final m = randomMap(800, seed: 21);
      final l = computeLayout(m, config: m.layout.copyWith(type: t));
      for (final area in [
        Rect2.fromCenter(Point2.zero, const Size2(600, 400)),
        Rect2(l.bounds.left, l.bounds.top, 300, 300),
        l.bounds,
      ]) {
        final expected = {for (final c in l.connectors) if (c.bounds.inflate(2).overlaps(area)) c.childId};
        expect(l.connectorsIn(area).map((c) => c.childId).toSet(), expected, reason: '$t $area');
      }
    }
  });

  test('hit testing finds the box under a point', () {
    final m = randomMap(500, seed: 9);
    final l = computeLayout(m);
    for (final b in l.boxes.values.take(100)) {
      expect(l.hitTest(b.rect.center)?.id, b.id);
    }
    expect(l.hitTest(Point2(l.bounds.right + 1000, 0)), isNull);
    final visible = l.boxesIn(Rect2.fromCenter(Point2.zero, const Size2(400, 400))).map((b) => b.id).toSet();
    expect(visible, contains(m.rootId));
    for (final b in l.boxes.values) {
      if (visible.contains(b.id)) continue;
      expect(b.rect.overlaps(Rect2.fromCenter(Point2.zero, const Size2(400, 400))), isFalse);
    }
  });

  test('5000 nodes lay out in every layout, without overlap', () {
    final m = randomMap(5000, seed: 11, maxChildren: 12);
    for (final t in types) {
      final l = computeLayout(m, config: m.layout.copyWith(type: t));
      expect(l.boxes, hasLength(5000));
      expectNoOverlap(l, '$t 5000');
    }
  });
}
