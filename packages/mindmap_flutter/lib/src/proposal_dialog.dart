import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

/// Texts of the proposal preview (English defaults).
class ProposalStrings {
  const ProposalStrings({
    this.title = 'Proposed changes',
    this.approve = 'Apply',
    this.dismiss = 'Dismiss',
    this.added = 'added',
    this.removed = 'removed',
    this.moved = 'moved',
    this.changed = 'changed',
    this.links = 'links',
    this.destructive = 'This removes content. It can be undone afterwards.',
  });
  final String title, approve, dismiss, added, removed, moved, changed, links, destructive;
}

/// Shows what an assistant's proposal would do (counts, the new and
/// changed nodes) and asks the person. True only when they approve; the
/// host then runs the edit through its own command path.
Future<bool> showProposalPreview(BuildContext context, MindMap current, ProposalPreview preview,
    {String? summary, ProposalStrings strings = const ProposalStrings()}) async {
  final s = preview.summary;
  final lines = <(IconData, String)>[];
  for (final c in preview.edit.changes) {
    if (c is! NodeChange) continue;
    final a = c.after, b = c.before;
    if (b == null && a != null) {
      final parent = preview.result.node(a.parentId ?? '')?.text ?? '';
      lines.add((Icons.add, parent.isEmpty ? a.text : '$parent › ${a.text}'));
    } else if (a == null && b != null) {
      lines.add((Icons.remove, b.text));
    } else if (a != null && b != null && a.text != b.text) {
      lines.add((Icons.edit, '${b.text} → ${a.text}'));
    }
  }
  final counts = [
    if (s.nodesAdded > 0) '${s.nodesAdded} ${strings.added}',
    if (s.nodesChanged > 0) '${s.nodesChanged} ${strings.changed}',
    if (s.nodesMoved > 0) '${s.nodesMoved} ${strings.moved}',
    if (s.nodesRemoved > 0) '${s.nodesRemoved} ${strings.removed}',
    if (s.relationshipsAdded + s.relationshipsRemoved + s.relationshipsChanged > 0)
      '${s.relationshipsAdded + s.relationshipsRemoved + s.relationshipsChanged} ${strings.links}',
  ].join(' · ');
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(strings.title),
      content: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (summary != null && summary.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(summary)),
          Text(counts, style: Theme.of(c).textTheme.labelLarge),
          if (s.isDestructive)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Icon(Icons.warning_amber, color: Theme.of(c).colorScheme.error),
                const SizedBox(width: 8),
                Expanded(child: Text(strings.destructive)),
              ]),
            ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final (icon, text) in lines.take(200)) ListTile(dense: true, leading: Icon(icon, size: 18), title: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(strings.dismiss)),
        FilledButton(key: const ValueKey('proposal-approve'), onPressed: () => Navigator.pop(c, true), child: Text(strings.approve)),
      ],
    ),
  );
  return ok ?? false;
}
