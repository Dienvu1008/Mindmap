# Mindmap: a reusable mind map engine and Flutter editor

Built for [LifeFlow](https://github.com/Dienvu1008/LifeFlow) and usable by any Flutter app on Windows and Android.

| Path | What |
|---|---|
| [`packages/mindmap_engine`](packages/mindmap_engine) | Pure Dart: model, rules, undoable edits, canonical versioned JSON, three-way merge, layouts, search, OPML / Markdown / FreeMind / SVG / PDF, AI proposal checking |
| [`packages/mindmap_flutter`](packages/mindmap_flutter) | Flutter: canvas (mouse, touch, keyboard), editor with panels, mini-map, PNG / SVG / PDF export |
| [`example`](example) | A standalone app: several maps as files, autosave, import and export |
| [`docs`](docs) | ADRs, architecture, LifeFlow audit and integration proposal, benchmarks, licences, device checklist |

## Status
- Phases 0–3 are done: audit, feasibility and architecture, engine, Flutter editor. Each is covered by headless tests ([docs/test-report.md](docs/test-report.md)).
- Phase 4, the LifeFlow integration, is **designed but not applied**: [ADR-0007](docs/adr/0007-lifeflow-integration.md) needs the owner's decisions D1–D5 (licence of this repository, how LifeFlow takes the packages, a `domain` dependency, navigation, schema v28).
- Windows and Android device checks have not been done yet: [docs/verification-checklist.md](docs/verification-checklist.md).

## Quick start
```dart
import 'package:mindmap_flutter/mindmap_flutter.dart';

final controller = MindMapController(map: MindMap.create(title: 'Ideas'));
controller.addEditListener((change) => save(const MindMapCodec().encode(change.after)));

// in a Scaffold body:
MindMapEditor(controller: controller);
```

## Develop
```
cd packages/mindmap_engine && dart pub get && dart analyze && dart test
cd packages/mindmap_flutter && flutter pub get && flutter analyze && flutter test
cd example && flutter run -d windows        # or an Android device
dart run packages/mindmap_engine/tool/benchmark.dart
```

## Decisions
[ADR-0001](docs/adr/0001-native-dart-engine.md) native engine · [0002](docs/adr/0002-package-boundaries.md) packages · [0003](docs/adr/0003-model-and-canonical-format.md) model and format · [0004](docs/adr/0004-edits-undo-and-merge.md) edits, undo, merge · [0005](docs/adr/0005-layout.md) layout · [0006](docs/adr/0006-import-export.md) import/export · [0007](docs/adr/0007-lifeflow-integration.md) LifeFlow (proposed)

## Licence
Not chosen yet (see ADR-0002). Until the owner adds a LICENSE file, all rights are reserved.
