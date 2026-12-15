# Test report (headless)

Run on 2026-12-15, Windows 11 development machine, Flutter 3.47.2 / Dart 3.13.2. These are headless results (`dart test`, `flutter test`). An automated run on a Windows PC and an Android phone is described in [verification-checklist.md](verification-checklist.md#automated-device-run-2026-12-15); the manual checklist there is still to be done.

| Suite | Command | Result |
|---|---|---|
| Boundaries | `dart run tools/check_boundaries.dart` | OK |
| `mindmap_engine` | `dart analyze --fatal-infos` / `dart test` | no issues / 102 passed |
| `mindmap_flutter` | `flutter analyze --fatal-infos` / `flutter test` | no issues / 43 passed |
| `example` | `flutter analyze --fatal-infos` / `flutter test` | no issues / 3 passed (store round trip and unreadable files left alone; format detection; list → editor → autosave) |
| `example` Windows build | `flutter build windows --release` | built `mindmap_example.exe` (compiles; not a usability check) |

## What the engine tests cover
| Area | File | Highlights |
|---|---|---|
| Order keys | `order_key_test.dart` | 3 000 random inserts stay valid, unique and ordered; 1 000 appends under 40 characters; 5 000 bulk keys under 12 |
| Commands | `commands_test.dart` | every command and its refusals (root, cycles, duplicates, limits); delete with relationships and exact undo; keep-children; multi-select moves; **property: 25 seeds × 60 random commands keep the map valid, undo-all returns the start byte for byte, redo-all the end** |
| Format | `codec_test.dart` | round trip of every field; equal content gives equal bytes regardless of insertion order; 30 random maps round-trip byte for byte (compact and pretty); newer version refused whole; migrations in order; 18 kinds of malformed input refused; depth and size limits; an invalid map is never written; cycles, orphans and second roots found |
| Layout | `layout_test.dart` | no overlap for all 5 layouts × 12 random maps, a 200-level chain and a 5 000-node map; determinism; growth directions; balanced uses both sides; radial rings; folding and focus; hit testing and culling |
| Merge | `merge_test.dart` | different nodes both kept; field-level merge; edited beats deleted; loops from two moves broken the same way in both orders; dropped relationships reported; **property: 40 seeds of concurrent random edits always merge into a valid map, the same for both argument orders, with no edited node lost** |
| Files | `formats_test.dart` | OPML and Markdown round trips with tricky text; unknown OPML attributes kept and written back; FreeMind with rich text, notes, folding, links, icons, attributes, and every unsupported element reported; SVG escaping, folded counts, determinism |
| Search, diff, AI | `search_and_ai_test.dart` | Vietnamese diacritics; tags; ancestors to expand; relationship diagnostics; proposals with keys, stale-version conflict, refusal of unknown ids/ops/cycles, destructive flag; diff round trip |
| PDF | `pdf_image_test.dart` | cross-reference offsets point at their objects; the image inflates back to the pixels; Unicode title |

## What the Flutter tests cover
| Area | File | Highlights |
|---|---|---|
| Controller | `controller_test.dart` | add/edit/undo/redo with focus; root rules; delete selection; refusals; read-only; folding moves selection; new node opens its branch; focus; search reveals and cycles; zoom keeps the focal point; fit shows all; arrow navigation; linking; replacing the map; large maps open folded unless a view is saved; pan and zoom notify only the viewport listeners; `showStart` fits or centres; a layout change recentres; a new child off screen is brought into view |
| Canvas | `canvas_test.dart` | root centred, semantics labels; click, Ctrl+click, canvas click; double-click edit, Enter stores, Escape cancels, Shift+Enter new line; Tab/Enter/Shift+Tab/Delete/Ctrl+Z/Space/arrows/F2; type-to-edit; mouse drag inside, before, never into own branch; pan and wheel zoom at the cursor, hit testing afterwards; touch drag pans and never moves a node; pinch zoom; long-press menu and long-press drag; right-click menu and the fold badge; Ctrl+L linking; a 1 021-node map |
| Editor and export | `editor_and_export_test.dart` | wide layout parts and toolbar; outline selection and folding; properties panel text, notes, shape, tags; host reference picker; narrow layout toolbar, Done and properties sheet; search bar; PNG signature, PDF header, SVG text with Vietnamese and escaping |
| Layout regression | `layout_regression_test.dart` | the canvas fills its space and takes a touch tap in the narrow and the wide layout |
| AI approval | `proposal_dialog_test.dart` | a proposal is shown with counts and a warning, nothing changes on Dismiss, Apply is one undoable edit |

## Defects found by the tests and fixed
- The narrow editor's canvas had zero width (a `Stack` sized to an empty child), so taps reached nothing. Fixed with `StackFit.expand`; regression test added.
- The canvas notified listeners while building when it replaced the text measurer. Fixed: the measurer is set silently and listeners are notified after the frame.
- Leaving the inline editor without Enter (Android "Done", the back key) did not store the text. Fixed: losing focus commits.
- Engine names clashed with Flutter's (`GrowthDirection`, `BorderStyle`). Renamed `BranchDirection`, `NodeBorderStyle`.

Found on devices (2026-12-15) and fixed: a new child could land off screen on a phone; a 1 001-node map opened fitted and unreadable; a tap inside the inline editor ended editing; panning rebuilt panels and toolbars on every frame and the mini-map redrew every box per frame (Android raster about 23 ms, now about 7; see [benchmarks.md](benchmarks.md#on-devices-flutter_driver-profile-builds)).
