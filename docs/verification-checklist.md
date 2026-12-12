# Windows and Android verification checklist

Headless results (unit and widget tests) are in [test-report.md](test-report.md). This checklist is for a person on real devices; nothing here is ticked until it was done on the device. Record the device, OS version, build (`flutter build windows` / `flutter build apk`) and date.

Build evidence so far: `flutter build windows --release` of `example/` succeeded on the development PC on 2026-12-12 (`build\windows\x64\runner\Release\mindmap_example.exe`, 318 s). That shows it compiles for Windows, not that it is usable. No Android build was made on this machine; CI builds an APK (`.github/workflows/ci.yml`, job `builds`).

Android note: the example keeps its files beside the app's cache folder (`Directory.systemTemp.parent/files`, see `example/lib/app_dirs.dart`). Check on the device that maps survive closing the app.

| | Windows (mouse, keyboard, high-DPI) | Android phone (touch) | Android tablet |
|---|---|---|---|
| Device / OS / date | | | |
| App starts, map list shows, a new map opens with the root centred | ☐ | ☐ | ☐ |
| Click / tap selects; Ctrl+click adds to the selection | ☐ | n/a | ☐ (keyboard) |
| Double-click / double-tap edits; Vietnamese Telex/VNI input composes correctly in the inline editor | ☐ | ☐ | ☐ |
| Enter, Tab, Shift+Tab, Delete, F2, Ctrl+Z, Ctrl+Shift+Z, Escape, arrows, Space | ☐ | hardware keyboard ☐ | ☐ |
| Toolbar: add child, add sibling, edit (✓ Done stores), delete, undo | ☐ | ☐ | ☐ |
| Drag a node onto another (inside), above/below (before/after); never into its own branch | ☐ (mouse drag) | ☐ (long-press, drag) | ☐ |
| Dragging the canvas pans and never moves a node (touch) | ☐ | ☐ | ☐ |
| Wheel zooms at the cursor; trackpad pinch and two-finger pan | ☐ | n/a | n/a |
| Pinch zooms around the fingers | n/a | ☐ | ☐ |
| Right-click / long-press menu: every entry works | ☐ | ☐ | ☐ |
| Fold with Space / the badge; the count shows; search reveals a folded hit | ☐ | ☐ | ☐ |
| Mini-map: tap and drag move the view | ☐ | ☐ | ☐ |
| Layouts: left-to-right, right-to-left, top-to-bottom, both sides, radial; no overlaps | ☐ | ☐ | ☐ |
| Themes: classic, dark, pastel | ☐ | ☐ | ☐ |
| Properties panel (wide) / sheet (narrow): notes, colours, shape, icon, tags, links | ☐ | ☐ | ☐ |
| Link two nodes (Ctrl+L / menu), label, reverse, remove | ☐ | ☐ | ☐ |
| Import pasted OPML, Markdown, FreeMind; the report lists what was not kept | ☐ | ☐ | ☐ |
| Export JSON, OPML, Markdown, PNG, SVG, PDF; files open in other apps | ☐ | ☐ | ☐ |
| Close and reopen: content, folding and zoom are back | ☐ | ☐ | ☐ |
| 1 000-node map (import `docs/samples/large.md`): pan and zoom stay smooth (note fps from the performance overlay) | ☐ | ☐ | ☐ |
| 5 000-node map (`docs/samples/large-5000.mindmap.json` via Import): open time, pan, zoom out to fit; record a DevTools timeline of the fit frame (is the level-of-detail drawing worth it?) | ☐ | ☐ | ☐ |
| Screen reader (Narrator / TalkBack) reads node texts and selection | ☐ | ☐ | ☐ |
| 150 % / 200 % display scaling: lines sharp, hit areas right | ☐ | n/a | n/a |
| Rotate the device: layout adapts, nothing lost | n/a | ☐ | ☐ |
