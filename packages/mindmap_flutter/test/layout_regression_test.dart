import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'support.dart';

void main() {
  // Regression: in the narrow layout the canvas once had zero width (its
  // Stack sized itself to an empty child), so taps reached nothing.
  for (final size in [const Size(400, 800), const Size(1400, 900)]) {
    testWidgets('the canvas fills its space and takes a touch tap at $size', (tester) async {
      final c = sampleController();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: MindMapEditor(controller: c))));
      await tester.pump();
      final canvas = tester.getRect(find.byType(MindMapCanvas));
      expect(canvas.width, greaterThan(size.width / 3));
      expect(c.viewportSize, canvas.size);
      final at = canvas.topLeft + nodeCenter(c, 'A');
      await tester.tapAt(at, kind: PointerDeviceKind.touch);
      await tester.pump();
      expect(c.view.selected, {'A'});
    });
  }
}
