import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'canvas.dart';
import 'controller.dart';
import 'minimap.dart';
import 'panels.dart';
import 'strings.dart';
import 'view_theme.dart';

/// A complete editor around a [MindMapCanvas], adapting to the width:
///
/// - wide (at least [wideBreakpoint]): toolbar on top, outline on the
///   left, canvas in the middle with zoom controls and mini-map, properties
///   on the right; keyboard and mouse first.
/// - narrow (phones): the canvas with a touch toolbar at the bottom;
///   properties and outline open as bottom sheets; long-press for the menu.
///
/// The host adds its own actions (import, export, AI, share) through
/// [actions] and [narrowActions]; the editor never stores anything.
class MindMapEditor extends StatefulWidget {
  const MindMapEditor({
    super.key,
    required this.controller,
    this.strings = const MindMapStrings(),
    this.viewTheme,
    this.actions = const [],
    this.narrowActions = const [],
    this.onPickReference,
    this.onOpenReference,
    this.resolveReference,
    this.themes = MindMapTheme.builtIn,
    this.wideBreakpoint = 900,
    this.showOutline = true,
    this.showProperties = true,
  });

  final MindMapController controller;
  final MindMapStrings strings;
  final MindMapViewTheme? viewTheme;

  /// Extra buttons of the wide toolbar.
  final List<Widget> actions;

  /// Extra entries of the narrow layout's "more" menu.
  final List<PopupMenuEntry<VoidCallback>> narrowActions;
  final Future<ResourceReference?> Function()? onPickReference;
  final void Function(ResourceReference ref)? onOpenReference;
  final ReferenceResolver? resolveReference;
  final List<MindMapTheme> themes;
  final double wideBreakpoint;
  final bool showOutline;
  final bool showProperties;

  @override
  State<MindMapEditor> createState() => _MindMapEditorState();
}

class _MindMapEditorState extends State<MindMapEditor> {
  late bool _outline = widget.showOutline;
  late bool _properties = widget.showProperties;
  bool _search = false;
  bool _minimap = true;

  MindMapController get c => widget.controller;
  MindMapStrings get s => widget.strings;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= widget.wideBreakpoint;
      return ListenableBuilder(listenable: c, builder: (context, _) => wide ? _wide(context) : _narrow(context));
    });
  }

  Widget _canvas() => MindMapCanvas(
        controller: c,
        strings: s,
        viewTheme: widget.viewTheme,
        onOpenReference: widget.onOpenReference,
      );

  Widget _linkBanner() => c.linkingFrom == null
      ? const SizedBox.shrink()
      : Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(
            child: Material(
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(s.linkHint),
                  TextButton(onPressed: c.cancelLinking, child: Text(s.cancel)),
                ]),
              ),
            ),
          ),
        );

  Widget _zoomControls() => Positioned(
        left: 12,
        bottom: 12,
        child: Material(
          elevation: 2,
          borderRadius: BorderRadius.circular(8),
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: s.zoomOut, icon: const Icon(Icons.remove), onPressed: () => c.zoomBy(1 / 1.2)),
            SizedBox(
              width: 48,
              child: ListenableBuilder(
                listenable: c.viewportListenable,
                builder: (_, __) => Text('${(c.view.zoom * 100).round()}%', textAlign: TextAlign.center),
              ),
            ),
            IconButton(tooltip: s.zoomIn, icon: const Icon(Icons.add), onPressed: () => c.zoomBy(1.2)),
            IconButton(tooltip: s.fitToScreen, icon: const Icon(Icons.fit_screen), onPressed: c.fitToScreen),
            IconButton(tooltip: s.centerRoot, icon: const Icon(Icons.center_focus_strong), onPressed: () => c.centerOn()),
          ]),
        ),
      );

  PopupMenuButton<LayoutType> _layoutMenu() => PopupMenuButton<LayoutType>(
        tooltip: s.layout,
        icon: const Icon(Icons.account_tree_outlined),
        enabled: !c.readOnly,
        onSelected: (t) => c.run((m, cmd) => cmd.setLayout(m, m.layout.copyWith(type: t))),
        itemBuilder: (_) => [
          for (final t in LayoutType.values) CheckedPopupMenuItem(value: t, checked: c.map.layout.type == t, child: Text(s.layoutNames[t.name] ?? t.name)),
        ],
      );

  PopupMenuButton<MindMapTheme> _themeMenu() => PopupMenuButton<MindMapTheme>(
        tooltip: s.theme,
        icon: const Icon(Icons.palette_outlined),
        enabled: !c.readOnly,
        onSelected: (t) => c.run((m, cmd) => cmd.setTheme(m, t)),
        itemBuilder: (_) => [
          for (final t in widget.themes) CheckedPopupMenuItem(value: t, checked: c.map.theme.name == t.name, child: Text(t.name)),
        ],
      );

  Widget _wide(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sel = c.primaryId;
    final ro = c.readOnly;
    final canNode = sel != null && !ro;
    final notRoot = canNode && sel != c.map.rootId;
    return Column(children: [
      Material(
        color: scheme.surfaceContainer,
        child: SizedBox(
          height: 48,
          child: Row(children: [
            const SizedBox(width: 4),
            IconButton(tooltip: '${s.undo} (Ctrl+Z)', icon: const Icon(Icons.undo), onPressed: c.history.canUndo && !ro ? c.undo : null),
            IconButton(tooltip: '${s.redo} (Ctrl+Shift+Z)', icon: const Icon(Icons.redo), onPressed: c.history.canRedo && !ro ? c.redo : null),
            const VerticalDivider(),
            IconButton(tooltip: '${s.addChild} (Tab)', icon: const Icon(Icons.subdirectory_arrow_right), onPressed: ro ? null : () => c.addChild()),
            IconButton(tooltip: '${s.addSibling} (Enter)', icon: const Icon(Icons.playlist_add), onPressed: notRoot ? () => c.addSibling() : null),
            IconButton(tooltip: '${s.delete} (Delete)', icon: const Icon(Icons.delete_outline), onPressed: notRoot ? () => c.deleteSelected() : null),
            IconButton(tooltip: '${s.link} (Ctrl+L)', icon: const Icon(Icons.share), onPressed: canNode ? () => c.startLinking() : null),
            const VerticalDivider(),
            _layoutMenu(),
            _themeMenu(),
            IconButton(
              tooltip: c.view.focusId == null ? s.focusBranch : s.showWholeMap,
              icon: Icon(c.view.focusId == null ? Icons.center_focus_weak : Icons.zoom_out_map),
              onPressed: c.view.focusId != null ? () => c.focusBranch(null) : (sel != null && sel != c.map.rootId ? () => c.focusBranch(sel) : null),
            ),
            c.view.collapsed.isEmpty
                ? IconButton(tooltip: s.collapseAll, icon: const Icon(Icons.unfold_less), onPressed: () => c.collapseToDepth(1))
                : IconButton(tooltip: s.expandAll, icon: const Icon(Icons.unfold_more), onPressed: c.expandAll),
            IconButton(tooltip: '${s.search} (Ctrl+F)', isSelected: _search, icon: const Icon(Icons.search), onPressed: () => setState(() => _search = !_search)),
            const Spacer(),
            ...widget.actions,
            IconButton(tooltip: s.outline, isSelected: _outline, icon: const Icon(Icons.list_alt), onPressed: () => setState(() => _outline = !_outline)),
            IconButton(tooltip: s.properties, isSelected: _properties, icon: const Icon(Icons.tune), onPressed: () => setState(() => _properties = !_properties)),
            const SizedBox(width: 4),
          ]),
        ),
      ),
      if (_search)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: MindMapSearchBar(controller: c, strings: s, onClose: () => setState(() => _search = false)),
        ),
      Expanded(
        child: Row(children: [
          if (_outline) ...[
            SizedBox(width: 260, child: MindMapOutline(controller: c, strings: s)),
            const VerticalDivider(width: 1),
          ],
          Expanded(
            child: _FindShortcut(
              onFind: () => setState(() => _search = true),
              child: Stack(fit: StackFit.expand, children: [
                Positioned.fill(child: _canvas()),
                _zoomControls(),
                if (_minimap)
                  Positioned(right: 12, bottom: 12, child: GestureDetector(onDoubleTap: () => setState(() => _minimap = false), child: MindMapMinimap(controller: c))),
                if (!_minimap)
                  Positioned(right: 12, bottom: 12, child: IconButton.filledTonal(icon: const Icon(Icons.map_outlined), onPressed: () => setState(() => _minimap = true))),
                if (c.linkingFrom != null) _linkBanner(),
              ]),
            ),
          ),
          if (_properties) ...[
            const VerticalDivider(width: 1),
            SizedBox(
              width: 320,
              child: MindMapPropertiesPanel(
                controller: c,
                strings: s,
                onPickReference: widget.onPickReference,
                onOpenReference: widget.onOpenReference,
                resolveReference: widget.resolveReference,
              ),
            ),
          ],
        ]),
      ),
    ]);
  }

  Future<void> _sheet(Widget Function(BuildContext) child) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.3,
          maxChildSize: 0.95,
          builder: (context, scroll) => PrimaryScrollController(controller: scroll, child: child(context)),
        ),
      );

  Widget _narrow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sel = c.primaryId;
    final ro = c.readOnly;
    final notRoot = sel != null && sel != c.map.rootId && !ro;
    final editing = c.view.editingId != null;
    return Column(children: [
      if (_search) Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: MindMapSearchBar(controller: c, strings: s, onClose: () => setState(() => _search = false))),
      Expanded(
        child: Stack(fit: StackFit.expand, children: [
          Positioned.fill(child: _canvas()),
          if (_minimap) Positioned(right: 8, top: 8, child: MindMapMinimap(controller: c, size: const Size(120, 80))),
          if (c.linkingFrom != null) _linkBanner(),
        ]),
      ),
      Material(
        color: scheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              IconButton(tooltip: s.undo, icon: const Icon(Icons.undo), onPressed: c.history.canUndo && !ro ? c.undo : null),
              IconButton(tooltip: s.addChild, icon: const Icon(Icons.subdirectory_arrow_right), onPressed: ro ? null : () => c.addChild()),
              IconButton(tooltip: s.addSibling, icon: const Icon(Icons.playlist_add), onPressed: notRoot ? () => c.addSibling() : null),
              editing
                  ? IconButton.filled(tooltip: s.done, icon: const Icon(Icons.check), onPressed: () => FocusManager.instance.primaryFocus?.unfocus())
                  : IconButton(tooltip: s.edit, icon: const Icon(Icons.edit), onPressed: sel != null && !ro ? () => c.beginEdit(sel) : null),
              IconButton(tooltip: s.delete, icon: const Icon(Icons.delete_outline), onPressed: notRoot ? () => c.deleteSelected() : null),
              PopupMenuButton<VoidCallback>(
                tooltip: s.more,
                icon: const Icon(Icons.more_vert),
                onSelected: (f) => f(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: c.redo, enabled: c.history.canRedo && !ro, child: Text(s.redo)),
                  PopupMenuItem(value: () => setState(() => _search = !_search), child: Text(s.search)),
                  PopupMenuItem(
                    value: () => _sheet((_) => MindMapPropertiesPanel(controller: c, strings: s, onPickReference: widget.onPickReference, onOpenReference: widget.onOpenReference, resolveReference: widget.resolveReference)),
                    enabled: sel != null,
                    child: Text(s.properties),
                  ),
                  PopupMenuItem(value: () => _sheet((_) => MindMapOutline(controller: c, strings: s)), child: Text(s.outline)),
                  PopupMenuItem(value: () => c.startLinking(), enabled: sel != null && !ro, child: Text(s.link)),
                  PopupMenuItem(value: c.fitToScreen, child: Text(s.fitToScreen)),
                  if (c.view.collapsed.isNotEmpty) PopupMenuItem(value: c.expandAll, child: Text(s.expandAll)),
                  if (c.view.collapsed.isEmpty) PopupMenuItem(value: () => c.collapseToDepth(1), child: Text(s.collapseAll)),
                  PopupMenuItem(value: () => setState(() => _minimap = !_minimap), child: Text(s.minimap)),
                  PopupMenuItem(
                    value: () => _pickLayout(),
                    enabled: !ro,
                    child: Text(s.layout),
                  ),
                  PopupMenuItem(value: () => _pickTheme(), enabled: !ro, child: Text(s.theme)),
                  if (c.view.focusId != null) PopupMenuItem(value: () => c.focusBranch(null), child: Text(s.showWholeMap)),
                  if (c.view.focusId == null && notRoot) PopupMenuItem(value: () => c.focusBranch(sel), child: Text(s.focusBranch)),
                  ...widget.narrowActions,
                ],
              ),
            ]),
          ),
        ),
      ),
    ]);
  }

  Future<void> _pickLayout() => _sheet((context) => ListView(children: [
        for (final t in LayoutType.values)
          ListTile(
            title: Text(s.layoutNames[t.name] ?? t.name),
            selected: c.map.layout.type == t,
            trailing: c.map.layout.type == t ? const Icon(Icons.check) : null,
            onTap: () {
              Navigator.pop(context);
              c.run((m, cmd) => cmd.setLayout(m, m.layout.copyWith(type: t)));
            },
          ),
      ]));

  Future<void> _pickTheme() => _sheet((context) => ListView(children: [
        for (final t in widget.themes)
          ListTile(
            title: Text(t.name),
            leading: CircleAvatar(backgroundColor: Color(t.background.value), child: CircleAvatar(radius: 8, backgroundColor: Color(t.branchColor(0).value))),
            selected: c.map.theme.name == t.name,
            onTap: () {
              Navigator.pop(context);
              c.run((m, cmd) => cmd.setTheme(m, t));
            },
          ),
      ]));
}

/// Ctrl+F (Cmd+F) opens the search.
class _FindShortcut extends StatelessWidget {
  const _FindShortcut({required this.onFind, required this.child});
  final VoidCallback onFind;
  final Widget child;
  @override
  Widget build(BuildContext context) => CallbackShortcuts(bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): onFind,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): onFind,
      }, child: child);
}
