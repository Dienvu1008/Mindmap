import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'controller.dart';
import 'strings.dart';

/// The built-in menu of a node (or of the empty canvas when [nodeId] is
/// null): the same actions as the keyboard and the toolbar.
Future<void> showMindMapContextMenu(
  BuildContext context, {
  required MindMapController controller,
  required Offset position,
  required String? nodeId,
  MindMapStrings strings = const MindMapStrings(),
  void Function(ResourceReference ref)? onOpenReference,
}) async {
  final c = controller;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final rect = RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size);
  final items = <PopupMenuEntry<void Function()>>[];
  void item(String label, IconData icon, void Function() action, {bool enabled = true}) => items.add(PopupMenuItem(
        value: action,
        enabled: enabled,
        child: ListTile(dense: true, leading: Icon(icon, size: 20), title: Text(label), contentPadding: EdgeInsets.zero),
      ));

  final ro = c.readOnly;
  if (nodeId == null) {
    item(strings.fitToScreen, Icons.fit_screen, c.fitToScreen);
    item(strings.centerRoot, Icons.center_focus_strong, () => c.centerOn());
    item(strings.expandAll, Icons.unfold_more, c.expandAll);
    item(strings.collapseAll, Icons.unfold_less, () => c.collapseToDepth(1));
    if (c.view.focusId != null) item(strings.showWholeMap, Icons.zoom_out_map, () => c.focusBranch(null));
  } else {
    final n = c.map.node(nodeId)!;
    final isRoot = n.isRoot;
    final hasKids = c.map.hasChildren(nodeId);
    final collapsed = c.view.collapsed.contains(nodeId);
    item(strings.edit, Icons.edit, () => c.beginEdit(nodeId), enabled: !ro);
    item(strings.addChild, Icons.subdirectory_arrow_right, () {
      c.select(nodeId);
      c.addChild();
    }, enabled: !ro);
    item(strings.addSibling, Icons.playlist_add, () {
      c.select(nodeId);
      c.addSibling();
    }, enabled: !ro && !isRoot);
    if (hasKids) item(collapsed ? strings.expand : strings.collapse, collapsed ? Icons.unfold_more : Icons.unfold_less, () => c.toggleCollapsed(nodeId));
    item(strings.link, Icons.share, () => c.startLinking(nodeId), enabled: !ro);
    item(strings.duplicate, Icons.copy_all, c.duplicateSelected, enabled: !ro && !isRoot);
    item(strings.promote, Icons.format_indent_decrease, c.promoteSelected, enabled: !ro && !isRoot);
    item(strings.demote, Icons.format_indent_increase, c.demoteSelected, enabled: !ro && !isRoot);
    if (hasKids) item(strings.focusBranch, Icons.center_focus_weak, () => c.focusBranch(nodeId));
    for (final r in n.references.take(5)) {
      if (onOpenReference != null) item(r.title ?? r.id, Icons.open_in_new, () => onOpenReference(r));
    }
    items.add(const PopupMenuDivider());
    item(strings.delete, Icons.delete_outline, () => c.deleteSelected(), enabled: !ro && !isRoot);
    if (hasKids) item(strings.deleteNodeOnly, Icons.delete_sweep_outlined, () => c.deleteSelected(mode: DeleteMode.keepChildren), enabled: !ro && !isRoot);
  }
  final action = await showMenu<void Function()>(context: context, position: rect, items: items);
  action?.call();
}
