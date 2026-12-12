# mindmap_engine

Pure Dart mind map engine. No Flutter, no database, no host types. One dependency: `xml` (MIT).

## Model
```dart
final ids = SequentialIdGenerator();            // or RandomIdGenerator(), or your own IdGenerator
var map = MindMap.create(title: 'Trip', ids: ids);
final cmds = MindMapCommands(ids: ids);

map = applyEdit(map, cmds.addChild(map, map.rootId, text: 'Flights'));
final flights = map.childrenOf(map.rootId).single.id;
map = applyEdit(map, cmds.addChild(map, flights, text: 'Compare prices'));
map = applyEdit(map, cmds.addReference(map, flights, const ResourceReference(kind: 'task', id: 't-42', title: 'Book')));
```
`MindMap`, `MindMapNode`, `MindMapRelationship` are immutable. Children come from parent id + order key. `validateMindMap(map)` lists every broken rule (cycles, orphans, missing ends, limits).

## Edits, undo, merge
- Every command returns an `Edit` (before/after of each item) or throws `EditRejected(code, message)`.
- `applyEdit` refuses an edit made against another value (`EditConflict`).
- `MindMapSession` keeps undo/redo; `edit.inverse` is exact.
- `diffMaps(a, b)` gives the edit from one value to another.
- `mergeMindMaps(base, a, b, prefer: MergeSide.a)` merges node by node. It reports every value it did not keep, and both argument orders give the same map.

## Storage
```dart
const codec = MindMapCodec();
final text = codec.encode(map);      // canonical: equal content, equal bytes
final back = codec.decode(text);     // strict; newer formats: UnsupportedMindMapVersion
```

## Layout
```dart
final layout = computeLayout(map, collapsed: {'n3'}, config: map.layout.copyWith(type: LayoutType.radial));
layout.boxes['n2']!.rect; layout.hitTest(Point2(10, 20)); layout.boxesIn(visibleRect);
```
Types: `leftToRight`, `rightToLeft`, `topToBottom`, `balanced`, `radial`. Boxes never overlap; positions are never stored.

## Search and view
`searchMindMap(map, 'viet')` ignores case and Vietnamese diacritics and can filter by tags. `ancestorsToExpand` and `diagnoseRelationships` support navigation. `MindMapViewState` holds what one device shows; it is not content.

## Files
| | Import | Export |
|---|---|---|
| `MindMapCodec` | ✓ | ✓ |
| `OpmlFormat` | ✓ | ✓ |
| `MarkdownOutlineFormat` | ✓ | ✓ (also `exportBranch`) |
| `FreeMindFormat` | ✓ | |
| `SvgExporter` | | ✓ |
| `pdfWithImage` | | ✓ (one page, an RGB image) |

Every import and export reports what it could not carry (`FormatNote`, with a level, a code and a count).

## Assistants
`mindMapContextOutline` gives the model the map as `[id] text` lines. `mindMapProposalInstructions` gives it the answer format. `MindMapProposal.parse(answer).preview(map, cmds)` returns one `Edit` and an `EditSummary`. The engine never calls a model; the host applies the edit only after approval.

## Tools
- `dart run tool/benchmark.dart`: timings for 100–5 000 nodes.
- `dart run tool/make_samples.dart <dir>`: sample maps for device checks.
