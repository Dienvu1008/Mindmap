import 'package:flutter/material.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'controller.dart';
import 'strings.dart';

const _palette = [
  0xFFFFFFFF, 0xFFFFEBEE, 0xFFFFF3E0, 0xFFFFFDE7, 0xFFE8F5E9, 0xFFE3F2FD, 0xFFEDE7F6, 0xFFECEFF1, //
  0xFFE53935, 0xFFFB8C00, 0xFFFDD835, 0xFF43A047, 0xFF1E88E5, 0xFF8E24AA, 0xFF546E7A, 0xFF212121,
];
const _icons = ['⭐', '❗', '❓', '✅', '❌', '💡', '⚠️', '📌', '🎯', '📅', '🔥', '❤️', '1️⃣', '2️⃣', '3️⃣'];

/// What a host says about a node's link to one of its items: its current
/// title, or null when it cannot be shown (gone, or not allowed here).
typedef ReferenceResolver = String? Function(ResourceReference ref);

/// The selected node's text, notes, look, tags, links to items and links
/// to other nodes. With several nodes selected, the look and tags apply to
/// all of them.
class MindMapPropertiesPanel extends StatelessWidget {
  const MindMapPropertiesPanel({
    super.key,
    required this.controller,
    this.strings = const MindMapStrings(),
    this.onPickReference,
    this.onOpenReference,
    this.resolveReference,
  });

  final MindMapController controller;
  final MindMapStrings strings;

  /// Lets the person choose an item of the host to link (null: none).
  final Future<ResourceReference?> Function()? onPickReference;
  final void Function(ResourceReference ref)? onOpenReference;
  final ReferenceResolver? resolveReference;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final ids = c.view.selected.where(c.map.contains).toList();
        if (ids.isEmpty) {
          return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(strings.noSelection, textAlign: TextAlign.center)));
        }
        final n = c.map.node(ids.first)!;
        final ro = c.readOnly;
        final t = Theme.of(context).textTheme;
        Widget title(String s) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(s, style: t.labelLarge));
        void style(NodeStyle Function(NodeStyle) f) => c.run((m, cmd) => cmd.updateStyle(m, ids, f));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (ids.length == 1) ...[
              _CommitField(key: ValueKey('text-${n.id}'), label: strings.text, value: n.text, readOnly: ro, onCommit: (v) => c.setText(n.id, v)),
              const SizedBox(height: 12),
              _CommitField(
                key: ValueKey('notes-${n.id}'),
                label: strings.notes,
                value: n.notes,
                readOnly: ro,
                minLines: 3,
                onCommit: (v) => c.run((m, cmd) => cmd.setNotes(m, n.id, v)),
              ),
            ],
            title(strings.background),
            _Swatches(selected: n.style.backgroundColor?.value, enabled: !ro, clearLabel: strings.clear, onPick: (v) => style((s) => v == null ? s.copyWith(clear: {'backgroundColor'}) : s.copyWith(backgroundColor: ArgbColor(v)))),
            title(strings.textColor),
            _Swatches(selected: n.style.textColor?.value, enabled: !ro, clearLabel: strings.clear, onPick: (v) => style((s) => v == null ? s.copyWith(clear: {'textColor'}) : s.copyWith(textColor: ArgbColor(v)))),
            title(strings.shape),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final sh in NodeShape.values)
                ChoiceChip(
                  label: Text(strings.shapeNames[sh.name] ?? sh.name),
                  selected: n.style.shape == sh,
                  onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(shape: sh) : s.copyWith(clear: {'shape'})),
                ),
            ]),
            title(strings.border),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final b in NodeBorderStyle.values)
                ChoiceChip(
                  label: Text(strings.borderNames[b.name] ?? b.name),
                  selected: n.style.border == b,
                  onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(border: b) : s.copyWith(clear: {'border'})),
                ),
            ]),
            title(strings.icon),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final i in _icons)
                ChoiceChip(
                  label: Text(i),
                  selected: n.style.icon == i,
                  onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(icon: i) : s.copyWith(clear: {'icon'})),
                ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilterChip(
                label: Text(strings.bold),
                selected: n.style.bold == true,
                onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(bold: true) : s.copyWith(clear: {'bold'})),
              ),
              FilterChip(
                label: Text(strings.italic),
                selected: n.style.italic == true,
                onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(italic: true) : s.copyWith(clear: {'italic'})),
              ),
              for (final a in TextAlignment.values)
                ChoiceChip(
                  label: Text(strings.alignNames[a.name] ?? a.name),
                  selected: n.style.textAlign == a,
                  onSelected: ro ? null : (on) => style((s) => on ? s.copyWith(textAlign: a) : s.copyWith(clear: {'textAlign'})),
                ),
            ]),
            title(strings.tags),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final tag in n.tags)
                InputChip(label: Text(tag), onDeleted: ro ? null : () => c.run((m, cmd) => cmd.removeTag(m, ids, tag))),
              if (!ro) _AddTag(label: strings.addTag, onAdd: (tag) => c.run((m, cmd) => cmd.addTag(m, ids, tag))),
            ]),
            if (ids.length == 1) ...[
              title(strings.references),
              for (final r in n.references) _referenceTile(c, n, r, ro),
              if (!ro && onPickReference != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add_link),
                    label: Text(strings.addReference),
                    onPressed: () async {
                      final ref = await onPickReference!();
                      if (ref != null) c.run((m, cmd) => cmd.addReference(m, n.id, ref));
                    },
                  ),
                ),
              title(strings.relationships),
              for (final r in c.map.relationshipsOf(n.id)) _relationshipTile(c, n.id, r, ro),
              if (!ro)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(icon: const Icon(Icons.share), label: Text(strings.link), onPressed: () => c.startLinking(n.id)),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _referenceTile(MindMapController c, MindMapNode n, ResourceReference r, bool ro) {
    final resolved = resolveReference == null ? (r.title ?? r.id) : resolveReference!(r);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(resolved == null ? Icons.link_off : Icons.link),
      title: Text(resolved ?? r.title ?? strings.missingReference, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(resolved == null ? '${r.kind} · ${strings.missingReference}' : r.kind),
      onTap: resolved == null || onOpenReference == null ? null : () => onOpenReference!(r),
      trailing: ro ? null : IconButton(icon: const Icon(Icons.close), tooltip: strings.delete, onPressed: () => c.run((m, cmd) => cmd.removeReference(m, n.id, r.key))),
    );
  }

  Widget _relationshipTile(MindMapController c, String nodeId, MindMapRelationship r, bool ro) {
    final other = c.map.node(r.sourceId == nodeId ? r.targetId : r.sourceId);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(r.sourceId == nodeId ? Icons.arrow_forward : Icons.arrow_back),
      title: Text(other?.text ?? '?', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: ro
          ? (r.label.isEmpty ? null : Text(r.label))
          : _CommitField(
              key: ValueKey('rel-${r.id}'),
              label: strings.relationshipLabel,
              value: r.label,
              dense: true,
              onCommit: (v) => v == r.label ? null : c.run((m, cmd) => cmd.updateRelationship(m, r.id, label: v)),
            ),
      onTap: other == null ? null : () {
        c.reveal(other.id);
        c.select(other.id);
        c.centerOn(other.id);
      },
      trailing: ro
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.swap_horiz), tooltip: strings.reverseRelationship, onPressed: () => c.run((m, cmd) => cmd.updateRelationship(m, r.id, reverse: true))),
              IconButton(icon: const Icon(Icons.close), tooltip: strings.removeRelationship, onPressed: () => c.run((m, cmd) => cmd.removeRelationship(m, r.id))),
            ]),
    );
  }
}

/// A text field that stores its value when it loses focus or on submit
/// (one undoable edit per change, not one per keystroke).
class _CommitField extends StatefulWidget {
  const _CommitField({super.key, required this.label, required this.value, required this.onCommit, this.readOnly = false, this.minLines = 1, this.dense = false});
  final String label;
  final String value;
  final void Function(String) onCommit;
  final bool readOnly;
  final int minLines;
  final bool dense;

  @override
  State<_CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<_CommitField> {
  late final _ctl = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_CommitField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != _ctl.text) _ctl.text = widget.value;
  }

  void _commit() {
    if (_ctl.text != widget.value) widget.onCommit(_ctl.text);
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _ctl,
        focusNode: _focus,
        readOnly: widget.readOnly,
        minLines: widget.minLines,
        maxLines: widget.minLines > 1 ? 8 : 1,
        decoration: InputDecoration(labelText: widget.label, isDense: widget.dense, border: widget.dense ? InputBorder.none : const OutlineInputBorder()),
        onSubmitted: (_) => _commit(),
      );
}

class _Swatches extends StatelessWidget {
  const _Swatches({required this.selected, required this.onPick, required this.enabled, required this.clearLabel});
  final int? selected;
  final void Function(int? value) onPick;
  final bool enabled;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final v in _palette)
        Semantics(
          button: true,
          selected: selected == v,
          label: '#${(v & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
          child: InkWell(
            onTap: enabled ? () => onPick(v) : null,
            customBorder: const CircleBorder(),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Color(v),
                shape: BoxShape.circle,
                border: Border.all(color: selected == v ? Theme.of(context).colorScheme.primary : outline, width: selected == v ? 3 : 1),
              ),
            ),
          ),
        ),
      IconButton(tooltip: clearLabel, icon: const Icon(Icons.format_color_reset), onPressed: enabled ? () => onPick(null) : null),
    ]);
  }
}

class _AddTag extends StatefulWidget {
  const _AddTag({required this.label, required this.onAdd});
  final String label;
  final void Function(String) onAdd;
  @override
  State<_AddTag> createState() => _AddTagState();
}

class _AddTagState extends State<_AddTag> {
  final _ctl = TextEditingController();
  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 140,
        child: TextField(
          key: const ValueKey('mindmap-add-tag'),
          controller: _ctl,
          decoration: InputDecoration(hintText: widget.label, isDense: true, prefixIcon: const Icon(Icons.sell_outlined, size: 18)),
          onSubmitted: (v) {
            if (v.trim().isEmpty) return;
            widget.onAdd(v.trim());
            _ctl.clear();
          },
        ),
      );
}

/// The map as an indented list (shown nodes; folded branches can be
/// opened here too). Tapping a row selects the node and brings it into
/// view.
class MindMapOutline extends StatelessWidget {
  const MindMapOutline({super.key, required this.controller, this.strings = const MindMapStrings()});
  final MindMapController controller;
  final MindMapStrings strings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final rows = <(MindMapNode, int)>[];
        final stack = <(String, int)>[(c.map.rootId, 0)];
        while (stack.isNotEmpty) {
          final (id, d) = stack.removeLast();
          rows.add((c.map.node(id)!, d));
          if (c.view.collapsed.contains(id)) continue;
          final kids = c.map.childrenOf(id);
          for (var i = kids.length - 1; i >= 0; i--) {
            stack.add((kids[i].id, d + 1));
          }
        }
        final scheme = Theme.of(context).colorScheme;
        return ListView.builder(
          itemCount: rows.length,
          itemExtent: 36,
          itemBuilder: (context, i) {
            final (n, d) = rows[i];
            final hasKids = c.map.hasChildren(n.id);
            final folded = c.view.collapsed.contains(n.id);
            final sel = c.view.selected.contains(n.id);
            return Material(
              color: sel ? scheme.secondaryContainer : Colors.transparent,
              child: InkWell(
                onTap: () {
                  c.reveal(n.id);
                  c.select(n.id);
                  c.ensureVisible(n.id);
                },
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: 8.0 + d * 16),
                  child: Row(children: [
                    SizedBox(
                      width: 28,
                      child: hasKids
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              iconSize: 18,
                              tooltip: folded ? strings.expand : strings.collapse,
                              icon: Icon(folded ? Icons.chevron_right : Icons.expand_more),
                              onPressed: () => c.toggleCollapsed(n.id),
                            )
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        n.text.isEmpty ? '…' : n.text.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: d == 0 ? const TextStyle(fontWeight: FontWeight.w600) : null,
                      ),
                    ),
                  ]),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// A search field with the count of hits and previous / next.
class MindMapSearchBar extends StatefulWidget {
  const MindMapSearchBar({super.key, required this.controller, this.strings = const MindMapStrings(), this.onClose, this.autofocus = true});
  final MindMapController controller;
  final MindMapStrings strings;
  final VoidCallback? onClose;
  final bool autofocus;
  @override
  State<MindMapSearchBar> createState() => _MindMapSearchBarState();
}

class _MindMapSearchBarState extends State<MindMapSearchBar> {
  late final _ctl = TextEditingController(text: widget.controller.searchQuery);
  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Row(children: [
        Expanded(
          child: TextField(
            key: const ValueKey('mindmap-search'),
            controller: _ctl,
            autofocus: widget.autofocus,
            decoration: InputDecoration(hintText: widget.strings.searchHint, prefixIcon: const Icon(Icons.search), isDense: true),
            onChanged: (v) => c.search(v),
            onSubmitted: (_) => c.nextHit(),
          ),
        ),
        const SizedBox(width: 8),
        Text(c.searchHits.isEmpty ? (c.searchQuery.isEmpty ? '' : widget.strings.noResults) : '${c.searchIndex + 1}/${c.searchHits.length}'),
        IconButton(icon: const Icon(Icons.keyboard_arrow_up), onPressed: c.searchHits.isEmpty ? null : () => c.nextHit(-1)),
        IconButton(icon: const Icon(Icons.keyboard_arrow_down), onPressed: c.searchHits.isEmpty ? null : () => c.nextHit()),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: widget.strings.cancel,
          onPressed: () {
            c.clearSearch();
            widget.onClose?.call();
          },
        ),
      ]),
    );
  }
}
