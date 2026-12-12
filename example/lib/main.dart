// A standalone mind map app on top of mindmap_flutter: several maps kept
// as files, autosave, import (OPML, Markdown, FreeMind, native JSON) and
// export (JSON, OPML, Markdown, PNG, SVG, PDF). It shows that the packages
// work without LifeFlow.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mindmap_flutter/mindmap_flutter.dart';

import 'app_dirs.dart';
import 'store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final dirs = appDirs();
  runApp(MindMapApp(store: MapStore(dirs.maps), exportDir: dirs.exports));
}

class MindMapApp extends StatelessWidget {
  const MindMapApp({super.key, required this.store, required this.exportDir});
  final MapStore store;
  final Directory exportDir;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mind maps',
        theme: ThemeData(colorSchemeSeed: const Color(0xFF1E88E5), useMaterial3: true),
        darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF1E88E5), brightness: Brightness.dark, useMaterial3: true),
        home: MapListPage(store: store, exportDir: exportDir),
      );
}

class MapListPage extends StatefulWidget {
  const MapListPage({super.key, required this.store, required this.exportDir});
  final MapStore store;
  final Directory exportDir;
  @override
  State<MapListPage> createState() => _MapListPageState();
}

class _MapListPageState extends State<MapListPage> {
  List<StoredMap> _maps = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final r = await widget.store.list();
    if (mounted) {
      setState(() {
        _maps = r.maps;
        _error = r.unreadable.isEmpty ? null : '${r.unreadable.length} file(s) could not be read and were left untouched: ${r.unreadable.join(', ')}';
      });
    }
  }

  Future<void> _open(MindMap map) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EditorPage(store: widget.store, map: map, exportDir: widget.exportDir)));
    await _reload();
  }

  Future<void> _create() async {
    final title = await _ask(context, 'New mind map', 'Title');
    if (title == null || title.trim().isEmpty) return;
    final map = MindMap.create(title: title.trim(), now: DateTime.now());
    await widget.store.save(map);
    await _open(map);
  }

  Future<void> _import() async {
    final text = await _ask(context, 'Import', 'Paste OPML, Markdown, FreeMind (.mm) or native JSON', multiline: true);
    if (text == null || text.trim().isEmpty) return;
    try {
      final r = importAny(text);
      await widget.store.save(r.map.copyWith(createdAt: DateTime.now().toUtc(), updatedAt: DateTime.now().toUtc()));
      if (!mounted) return;
      if (r.notes.isNotEmpty) await showReport(context, 'Imported with notes', r.notes);
      await _open(r.map);
    } on Exception catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not imported: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mind maps'), actions: [
          IconButton(tooltip: 'Import', icon: const Icon(Icons.file_download_outlined), onPressed: _import),
        ]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('New map')),
        body: Column(children: [
          if (_error != null) MaterialBanner(content: Text(_error!), actions: [TextButton(onPressed: () => setState(() => _error = null), child: const Text('OK'))]),
          Expanded(
            child: _maps.isEmpty
                ? const Center(child: Text('No maps yet'))
                : ListView(children: [
                    for (final m in _maps)
                      ListTile(
                        leading: const Icon(Icons.account_tree_outlined),
                        title: Text(m.map.title),
                        subtitle: Text('${m.map.nodeCount} nodes · ${m.modified.toLocal().toString().substring(0, 16)}'),
                        onTap: () => _open(m.map),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text('Delete "${m.map.title}"?'),
                                content: const Text('The file is moved to the trash folder of the app.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await widget.store.trash(m.map.id);
                              await _reload();
                            }
                          },
                        ),
                      ),
                  ]),
          ),
        ]),
      );
}

/// Reads any supported text: native JSON first, then FreeMind, OPML and
/// Markdown by their first characters.
ImportResult importAny(String text) {
  final t = text.trimLeft();
  if (t.startsWith('{')) return ImportResult(const MindMapCodec().decode(t));
  if (t.startsWith('<')) {
    final head = t.length > 400 ? t.substring(0, 400) : t;
    return head.contains('<opml') ? const OpmlFormat().import(t) : const FreeMindFormat().import(t);
  }
  return const MarkdownOutlineFormat().import(t);
}

class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.store, required this.map, required this.exportDir});
  final MapStore store;
  final MindMap map;
  final Directory exportDir;
  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final MindMapController _c;
  Timer? _save;
  String _status = 'Saved';

  @override
  void initState() {
    super.initState();
    _c = MindMapController(map: widget.map, view: widget.store.loadView(widget.map.id), clock: DateTime.now);
    _c.addEditListener((_) => _scheduleSave());
  }

  void _scheduleSave() {
    _save?.cancel();
    setState(() => _status = 'Editing…');
    _save = Timer(const Duration(milliseconds: 600), _saveNow);
  }

  Future<void> _saveNow() async {
    _save?.cancel();
    try {
      await widget.store.save(_c.map);
      await widget.store.saveView(_c.map.id, _c.view);
      if (mounted) setState(() => _status = 'Saved');
    } on Exception catch (e) {
      if (mounted) setState(() => _status = 'Not saved: $e');
    }
  }

  Future<void> _export(String kind) async {
    final m = _c.map;
    final base = m.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    List<FormatNote> notes = const [];
    final List<int> bytes;
    switch (kind) {
      case 'json':
        bytes = utf8.encode(const MindMapCodec().encode(m, pretty: true));
      case 'opml':
        final r = const OpmlFormat().export(m);
        notes = r.notes;
        bytes = utf8.encode(r.content);
      case 'md':
        final r = const MarkdownOutlineFormat().export(m);
        notes = r.notes;
        bytes = utf8.encode(r.content);
      case 'svg':
        final r = MindMapExport.svg(_c);
        notes = r.notes;
        bytes = utf8.encode(r.content);
      case 'png':
        bytes = await MindMapExport.png(_c);
      default:
        bytes = await MindMapExport.pdf(_c);
    }
    await widget.exportDir.create(recursive: true);
    final f = File('${widget.exportDir.path}${Platform.pathSeparator}$base.${kind == 'md' ? 'md' : kind}');
    await f.writeAsBytes(bytes, flush: true);
    if (!mounted) return;
    if (notes.isNotEmpty) {
      await showReport(context, 'Exported to ${f.path}', notes);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported to ${f.path}')));
    }
  }

  @override
  void dispose() {
    if (_save?.isActive ?? false) _saveNow();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const kinds = {'json': 'Native JSON', 'opml': 'OPML', 'md': 'Markdown', 'png': 'PNG image', 'svg': 'SVG image', 'pdf': 'PDF'};
    final exportMenu = PopupMenuButton<String>(
      tooltip: 'Export',
      icon: const Icon(Icons.ios_share),
      onSelected: _export,
      itemBuilder: (_) => [for (final e in kinds.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
    );
    return Scaffold(
      appBar: AppBar(
        title: ListenableBuilder(listenable: _c, builder: (_, __) => Text(_c.map.title)),
        actions: [
          Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(_status, style: Theme.of(context).textTheme.bodySmall))),
          IconButton(
            tooltip: 'Rename',
            icon: const Icon(Icons.drive_file_rename_outline),
            onPressed: () async {
              final t = await _ask(context, 'Rename', 'Title', initial: _c.map.title);
              if (t != null) _c.run((m, cmd) => cmd.setTitle(m, t));
            },
          ),
          exportMenu,
        ],
      ),
      body: SafeArea(child: MindMapEditor(controller: _c, onOpenReference: (r) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${r.kind}: ${r.id}'))))),
    );
  }
}

Future<String?> _ask(BuildContext context, String title, String label, {String initial = '', bool multiline = false}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: ctl,
          autofocus: true,
          minLines: multiline ? 8 : 1,
          maxLines: multiline ? 16 : 1,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          onSubmitted: multiline ? null : (v) => Navigator.pop(c, v),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('OK')),
      ],
    ),
  );
}

Future<void> showReport(BuildContext context, String title, List<FormatNote> notes) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          child: ListView(shrinkWrap: true, children: [
            for (final n in notes)
              ListTile(
                dense: true,
                leading: Icon(n.level == NoteLevel.warning ? Icons.warning_amber : Icons.info_outline),
                title: Text(n.message),
                subtitle: Text('${n.code} × ${n.count}'),
              ),
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
