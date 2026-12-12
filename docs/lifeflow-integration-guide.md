# Using the packages from LifeFlow (integration example)

This is the shape of the integration proposed in [ADR-0007](adr/0007-lifeflow-integration.md). It is **not yet applied to LifeFlow**: it waits for the owner's decisions D1–D5. The snippets use LifeFlow's real types (`Command`, `CommandHandler`, `DriftTx`, `DomainRejection`, `HandlerOutcome`) as they are on `main` at 807dfd3.

## 1. Dependencies (D2 = git, pinned)
```yaml
# packages/domain/pubspec.yaml (D3), packages/application, packages/ui
dependencies:
  mindmap_engine:
    git: {url: https://github.com/Dienvu1008/Mindmap, path: packages/mindmap_engine, ref: v0.1.0}
# packages/ui/pubspec.yaml
  mindmap_flutter:
    git: {url: https://github.com/Dienvu1008/Mindmap, path: packages/mindmap_flutter, ref: v0.1.0}
```
Then `dart run tools/fitness/ff_arch_07_licenses.dart --detect`, review, and add the two lines with the licence chosen in D1.

## 2. The handler's body check (infrastructure)
```dart
import 'package:mindmap_engine/mindmap_engine.dart';

/// The body as stored: read, checked and written again in canonical form,
/// so the same content is always the same bytes (as documents, ADR-0066).
String mindMapBody(Object? raw) {
  if (raw is! String) throw DomainRejection('a body is needed');
  try {
    return const MindMapCodec().encode(const MindMapCodec().decode(raw));
  } on UnsupportedMindMapVersion {
    throw DomainRejection('the mind map was written by a newer app');
  } on MindMapFormatException catch (e) {
    throw DomainRejection('the mind map cannot be read: ${e.message}');
  }
}

/// Every reference to a LifeFlow item must be live and in this workspace.
Future<void> checkReferences(AppDatabase db, String ws, MindMap map) async {
  for (final n in map.nodes.values) {
    for (final r in n.references) {
      if (r.kind == 'url') continue;
      final itemWs = await workspaceOfItem(db, r.kind, r.id); // tasks, events, goals, documents, ...
      if (itemWs != ws) throw DomainRejection('a linked ${r.kind} is not in this workspace');
    }
  }
}
```
`save` then follows `DocumentCommandHandler`'s `save` case: refuse "nothing changed" by comparing canonical texts, write the row, write one `mind_map_revisions` row, rewrite the map's `mind_map_links`, each with its outbox row, all inside the gateway's transaction.

## 3. The page (ui)
```dart
class MindMapPage extends ConsumerStatefulWidget { ... }

class _MindMapPageState extends ConsumerState<MindMapPage> {
  late final MindMapController c;
  Timer? _idle;
  int _version = 0;
  late MindMap _base; // the value stored at _version (the last save this page made or read)

  @override
  void initState() {
    super.initState();
    final view = ref.read(mindMapQueriesProvider).mindMapNow(widget.id); // MindMapView
    _version = view.version;
    c = MindMapController(map: view.map, ids: UuidV7Ids(), readOnly: view.isUnreadable || !view.canEdit);
    c.addEditListener((_) {
      _idle?.cancel();
      _idle = Timer(documentIdleSave, _save); // the documents' idle save
    });
  }

  Future<void> _save() async {
    final r = await ref.read(mindMapServiceProvider).save(widget.id, title: c.map.title, body: const MindMapCodec().encode(c.map), expectedVersion: _version);
    switch (r) {
      case CommandOk(:final newVersion):
        _version = newVersion.value;
        _base = c.map;
      case CommandFailure(kind: CommandFailureKind.versionConflict):
        // Another device or the sync changed it: merge, keep both as revisions.
        final stored = await ref.read(mindMapQueriesProvider).mindMap(widget.id);
        final merged = mergeMindMaps(_base, c.map, stored!.map, prefer: MergeSide.a);
        c.replaceMap(merged.map);
        _version = stored.version;
        _base = stored.map;
        _showReview(merged.conflicts);
        await _save();
      case CommandFailure():
        _showFailure(r);
    }
  }

  @override
  Widget build(BuildContext context) => MindMapEditor(
        controller: c,
        strings: mindMapStringsOf(context), // from the ARB files
        onPickReference: () => pickLifeFlowItem(context, ref), // search in the shown space
        resolveReference: (r) => ref.read(referenceTitlesProvider)[r.key], // null: missing or not here
        onOpenReference: (r) => context.go(routeOf(r)), // go_router
      );
}
```

## 4. An AI proposal (application)
```dart
final outline = mindMapContextOutline(map, fromId: nodeId);
// item: AiContextItem(ref: RecordRef('mindMap', id), classification: confidential, title: map.title, text: outline, version: version)
// instructions: '$task\n$mindMapProposalInstructions'
final proposal = MindMapProposal.parse(answer);           // refuses malformed answers whole
final preview = proposal.preview(map, MindMapCommands(ids: UuidV7Ids()));
// show EditSummary; on approval: one save command with expectedVersion: version and aiProvenance
final next = applyEdit(map, preview.edit);
```
