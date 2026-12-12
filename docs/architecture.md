# Architecture

```mermaid
flowchart TB
  subgraph host[Host app: LifeFlow or the example]
    UI[Pages, navigation, strings] --> SVC[Host services: storage, commands, auth, AI]
  end
  subgraph flutter[mindmap_flutter]
    ED[MindMapEditor] --> CV[MindMapCanvas]
    ED --> PN[Panels: outline, properties, search, mini-map]
    CV --> CT[MindMapController]
    PN --> CT
    CV --> PT[MindMapPainter + FlutterNodeSizer]
    EX[MindMapExport: PNG, SVG, PDF] --> PT
  end
  subgraph engine[mindmap_engine, pure Dart]
    SE[MindMapSession + EditHistory] --> AP[applyEdit]
    CM[MindMapCommands] --> AP
    AP --> MD[Model + validateMindMap]
    CO[MindMapCodec] --> MD
    LY[computeLayout] --> MD
    MG[mergeMindMaps, diffMaps] --> MD
    FM[OPML, Markdown, FreeMind, SVG, PDF] --> MD
    AI[MindMapProposal] --> CM
    SR[search, view state] --> MD
  end
  UI --> ED
  CT --> SE
  CT --> LY
  SVC -. SessionChange .- CT
  SVC --> CO
  SVC --> MG
  SVC --> AI
```

## Flow of one edit
1. A gesture or key calls the controller (`addChild`, `moveTo`, `run(...)`).
2. `MindMapCommands` computes an `Edit` from the current value, or refuses (`EditRejected`, shown as a snack bar with the host's translation).
3. `MindMapSession.apply` checks and applies it, records it for undo, and tells listeners.
4. The controller updates the view state (selects the edit's focus, opens folded ancestors), drops its cached layout and notifies widgets.
5. The host's edit listener receives the `SessionChange` and stores the new value its own way. LifeFlow sends one `save` command per pause in typing; the example writes a file.

## Where things live
| Concern | Package | Files |
|---|---|---|
| Model, ids, order keys, styles, themes, references | engine | `src/model/*` |
| Rules and limits | engine | `src/model/validation.dart` |
| Commands, edits, undo, diff, merge, branches | engine | `src/edit/*` |
| Canonical JSON and versions | engine | `src/format/*` |
| Layouts, hit testing index | engine | `src/layout/*` |
| Search, view state, relationship diagnostics | engine | `src/view/*` |
| Import and export adapters | engine | `src/formats/*` |
| AI proposals | engine | `src/ai/proposal.dart` |
| Style resolution shared by painters | engine | `src/render/resolved_style.dart` |
| Controller (state, viewport, navigation, search) | flutter | `src/controller.dart` |
| Canvas: pointers, keys, inline editor, semantics | flutter | `src/canvas.dart` |
| Painting, text measurement | flutter | `src/painter.dart`, `src/text_sizer.dart` |
| Editor, panels, mini-map, menus | flutter | `src/editor.dart`, `src/panels.dart`, `src/minimap.dart`, `src/context_menu.dart` |
| Export to images and PDF | flutter | `src/export.dart` |

## Input model
| | Mouse and keyboard (Windows) | Touch (Android) |
|---|---|---|
| Select | click; Ctrl/Shift-click adds | tap |
| Edit | double-click, F2, or type | double-tap, toolbar ✎, or a hardware keyboard |
| Move a node | drag it (before/after/inside by where it is dropped) | long-press, then drag |
| Pan | drag the empty canvas, Shift+wheel, trackpad | drag anywhere (never moves a node) |
| Zoom | wheel at the cursor, Ctrl+= / Ctrl+-, trackpad pinch | pinch |
| Menu | right-click | long-press and release |
| Fold | Space, the count badge, menu | the badge, menu |

Shortcuts (no conflict with text entry: none of them act while the inline editor or any text field has focus): Enter sibling (Shift+Enter before), Tab child, Shift+Tab promote, Delete/Backspace delete (Shift: keep children), F2 edit, Ctrl+Z undo, Ctrl+Shift+Z or Ctrl+Y redo, Escape cancel, arrows navigate by layout, Alt+Up/Down reorder, Ctrl+D duplicate, Ctrl+A select all, Ctrl+L link, Ctrl+0 fit, Home centre the root, `.` centre the selection, Ctrl+F search. In the inline editor: Enter stores, Shift+Enter new line, Escape cancels, Tab stores and adds a child.

## Extension points (M7)
- **Node metadata** (`metadata`, namespaced keys): attachments (a file hash, as LifeFlow's `sha256:` references), images, audio notes, presentation order. The engine keeps and merges them; a host draws or opens them.
- **Map extensions** (`extensions`): host data for the whole map (templates' origin, presentation settings).
- **Templates**: a template is a `BranchSpec` (or a whole map file) inserted with `insertBranches`.
- **Multiple maps**: one map per record or file; the example lists many.
- **Branch filtering**: `focusBranch`, `collapseToDepth`, tag search (`SearchOptions.tags`).
- **Presentation mode**: walk `preorder()` with `focusBranch` and `centerOn` per step (not built).
- **Rich text in nodes**: the text is plain; a later format version can add marks through a migration (ADR-0003 §6).
