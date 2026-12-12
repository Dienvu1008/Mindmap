# mindmap_flutter

A Flutter mind map editor on top of `mindmap_engine` (re-exported). No persistence and no state-management framework: a `ChangeNotifier` controller.

```dart
final c = MindMapController(map: map, ids: myIds, view: savedViewState);
c.addEditListener((change) => store(change.after));   // every edit, undo and redo

Scaffold(body: MindMapEditor(
  controller: c,
  strings: myTranslations,                       // MindMapStrings
  onPickReference: () => pickItem(context),      // Future<ResourceReference?>
  resolveReference: (ref) => titleOf(ref),       // null: shown as "Not available"
  onOpenReference: (ref) => openItem(ref),
  actions: [IconButton(icon: const Icon(Icons.ios_share), onPressed: export)],
));
```

## Parts
| Widget / class | Role |
|---|---|
| `MindMapController` | the map (through an undoable session), selection, folding, focus, viewport (`zoomAt`, `fitToScreen`, `centerOn`), keyboard navigation, search, linking |
| `MindMapCanvas` | the map alone: pointer and keyboard handling, inline editor, context menu, semantics |
| `MindMapEditor` | canvas, toolbar, outline, properties, search, mini-map; wide and narrow layouts |
| `MindMapOutline`, `MindMapPropertiesPanel`, `MindMapSearchBar`, `MindMapMinimap` | the parts, for your own layout |
| `MindMapExport.png / .svg / .pdf` | images and a one-page PDF of what is shown |
| `showProposalPreview` | shows an assistant's `ProposalPreview` (counts, new and changed nodes, a warning for deletions) and returns true only on approval |
| `MindMapViewTheme` | selection, search-hit and drop colours; base text style |

Input on each platform, and the shortcuts: [../../docs/architecture.md](../../docs/architecture.md#input-model).

## Notes
- PDF export uses `dart:io` (zlib), so it works on native platforms only.
- Text is measured with the app's text scaler; `FlutterNodeSizer` caches paragraphs and paints exactly what it measured.
