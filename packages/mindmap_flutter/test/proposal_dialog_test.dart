import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'support.dart';

void main() {
  testWidgets('a proposal is shown and applied only after approval, as one undoable edit', (tester) async {
    final c = sampleController();
    final proposal = MindMapProposal.parse(
        '{"summary":"Two ideas","operations":[{"op":"addBranch","parent":"C","branch":{"text":"Idea","children":[{"text":"Detail"}]}},{"op":"delete","node":"B1"}]}');
    final preview = proposal.preview(c.map, c.commands);
    bool? approved;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            approved = await showProposalPreview(context, c.map, preview, summary: proposal.summary);
            if (approved!) c.run((m, _) => preview.edit);
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Two ideas'), findsOneWidget);
    expect(find.text('2 added · 1 removed'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber), findsOneWidget, reason: 'a delete is flagged');
    expect(find.text('C › Idea'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(approved, isFalse);
    expect(c.map.contains('B1'), isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('proposal-approve')));
    await tester.pumpAndSettle();
    expect(c.map.contains('B1'), isFalse);
    expect(c.map.childrenOf('C').single.text, 'Idea');
    c.undo();
    expect(c.map.contains('B1'), isTrue);
    expect(c.map.childrenOf('C'), isEmpty);
  });
}
