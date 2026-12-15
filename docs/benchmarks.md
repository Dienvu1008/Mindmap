# Benchmarks

Machine: Windows development PC, 8 cores, Dart 3.13.2 (JIT, `dart run`) and Flutter 3.47.2 (`flutter test`, software rendering, test font). **Other work was running at the same time** (LifeFlow's app test suite and a Windows build), so treat these as upper bounds on this machine. Medians of 7 runs after a warm-up. Device frame times are at the end ([On devices](#on-devices-flutter_driver-profile-builds)).

Maps are realistic shapes: mostly bushy, sometimes deep; text of 2 to 8 words, notes on every 7th node.

## Engine (`dart run tool/benchmark.dart`), milliseconds
| nodes | build | encode | decode | layout LTR | layout balanced | layout radial | edit | search | duplicate + undo a branch | JSON size |
|---|---|---|---|---|---|---|---|---|---|---|
| 100 | 4.56 | 4.82 | 6.25 | 1.71 | 4.66 | 2.44 | 0.15 | 4.48 | 3.93 | 7 KB |
| 500 | 20.39 | 28.82 | 38.19 | 4.08 | 16.94 | 5.89 | 0.64 | 4.99 | 5.75 | 33 KB |
| 1 000 | 10.11 | 13.01 | 14.95 | 7.26 | 12.02 | 5.66 | 0.48 | 4.58 | 10.34 | 66 KB |
| 5 000 | 43.76 | 56.11 | 39.56 | 33.65 | 65.48 | 42.03 | 3.51 | 17.10 | 17.55 | 336 KB |

RSS after the runs: 271 MB (one process holding every map of every size). The 500 row is above the 1 000 row in several columns: JIT compilation and garbage collection during that size's runs, under the background load. The trend from 1 000 to 5 000 is the meaningful part.

Reading the table:
- **Layout** stays well under one frame budget per edit up to 1 000 nodes. At 5 000 nodes it takes tens of milliseconds, but it runs only when the tree, folding or focus changes, not while panning or zooming. Panning reuses the layout and repaints.
- **Edit** (command plus `applyEdit` with its local checks) stays in the low milliseconds; the map copy is O(n).
- **Encode/decode** run on open and on each (debounced) save.
- **Search** folds every text on each query; at 5 000 nodes it is still below one keystroke's budget.

## Bottleneck found and fixed
The first run spent part of each layout walking every node's ancestors for its branch colour index (O(n·depth)). The index now passes down the preorder walk (O(n)). Before (first run, same load):

| nodes | layout LTR | layout balanced | layout radial |
|---|---|---|---|
| 1 000 | 6.38 | 11.11 | 6.15 |
| 5 000 | 57.16 | 83.41 | 51.23 |

## Flutter rendering (`flutter test benchmark/render_benchmark_test.dart`), milliseconds
| nodes | first frame | pan frame | zoomed-out frame | edit + frame |
|---|---|---|---|---|
| 100 | 1 190.1 | 39.1 | 159.1 | 142.0 |
| 500 | 259.7 | 26.8 | 200.7 | 168.7 |
| 1 000 | 453.3 | 26.7 | 174.8 | 166.1 |
| 5 000 | 1 583.8 | 58.7 | 206.2 | 193.8 |

**These are not device frame times.** `flutter_test` renders in software with a test font, and each step includes the harness's own event dispatch and pump. What they show:
- The 100-node first frame (1.2 s) is the first widget test of the process, with framework warm-up; the later rows grow with the text to measure (about 1.6 s for 5 000 nodes in this harness).
- Pan frames stay at 27–59 ms across sizes: culling works, and the cost does not grow with the map.
- Zoom and edit frames cost about 150–200 ms at **every** size, even 100 nodes, so this is a fixed cost of the harness (likely glyph rasterization at a new scale in the software renderer), not of the map.

## Level of detail: measured, no gain shown here
Below about 5 screen pixels of text, nodes now draw a bar in the text colour instead of text. In this harness the zoomed-out 5 000-node frame went from 182.9 ms (before) to 206.2 ms (after, within noise), so text painting was **not** the dominant cost here. The change is kept because such text cannot be read anyway; whether it speeds up a device frame is open until the device profiling item of the checklist (DevTools timeline on Windows and a mid-range Android phone) is done.

- **First frame** includes measuring every node's text once (`FlutterNodeSizer` caches paragraphs; later frames reuse them).
- **Pan frame**: one pointer move and one frame. Painting is culled to the visible boxes through the layout's grid index.
- **Zoomed-out frame**: fit to screen, so every node is visible at once (the worst case for painting).
- **Edit + frame**: change one node's text, relayout, repaint.

## On devices (flutter_driver, profile builds)
2026-12-15. `example/test_driver/app_test.dart` imports a 1 001-node Markdown outline (10 topics × 99 ideas), then pans it with six 600 ms drags inside `traceAction`; figures are `TimelineSummary` averages per frame, in milliseconds (budget 16.7 at 60 Hz).

- Windows: the development PC, Windows 11, `flutter drive -d windows --profile`.
- Android: Samsung Galaxy Note 10+ (SM-N975F), Android 12, over wireless adb, `--profile`.

| run | case | Android build | Android raster | Windows build | Windows raster |
|---|---|---|---|---|---|
| before the fixes | unfolded | 19.0 | 22.8 | | |
| viewport notifier, connector grid | unfolded | 13.9 | 22.9 | | |
| | folded | 9.6 | 7.7 | | |
| | folded, mini-map off | 9.6 | 6.4 | | |
| mini-map as a cached image (final) | unfolded | 5.6 | 6.7 | 4.8 | 8.3 |
| | folded | 3.5 | 5.0 | 2.8 | 5.2 |
| | folded, mini-map off | 4.4 | 5.8 | | |

What changed, and what each step showed:
- **Panning rebuilt the whole editor.** A pan notified the controller, so toolbars, panels and the outline rebuilt on every frame. Pan and zoom now notify `viewportListenable` only; the canvas and the mini-map listen to both. Android build time went from 19.0 to 13.9 ms. The further drop to 5.6 ms came with the mini-map change below; likely because recording a thousand-box picture each frame was UI-thread work too, but that was not measured separately.
- **Connectors were found by walking every edge.** The layout now keeps a grid index of connectors (`MindMapLayout.connectorsIn`); lines over 256 cells go in a separate short list.
- **The mini-map drew every box on every frame.** Raster stayed at 23 ms unfolded; switching the mini-map off took 1.3 ms off even the folded map. The boxes are now drawn once per layout into an image (`toImageSync`); a frame draws that image and the view frame. Unfolded Android raster went from 22.9 to 6.7 ms; the mini-map now costs under 1 ms.
- **A large map opened unreadable** (1 001 nodes fitted to a phone screen). A map over 200 nodes with no saved view now opens with its first-level branches folded (`autoCollapseAbove`), and `showStart` fits the map only when that stays at 60 % zoom or more, else centres the root at 100 %.

Run-to-run spread on the phone is about ±1 ms (runs 4 to 6 of the same code: unfolded raster 6.8, 7.9, 6.7). Windows has no mini-map-off row: the wide layout has no mini-map toggle in the script.

## Memory
The engine benchmark process peaked at the RSS shown under its table (it holds all maps of every size at once). The 5 000-node map is 336 KB of canonical JSON.
