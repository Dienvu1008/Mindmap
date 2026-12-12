# Mind map engine candidates: research findings

Scope: web research only, no code changes. Target is a Flutter app (Windows + Android, local-first, pure-Dart domain layer). License policy is ADR-0018: permissive licenses are allowed; AGPL, GPL, SSPL and unknown licenses are rejected without an owner decision.

"Today" for this research is about 2026-12-12 (the latest GitHub `updated_at` values seen). pub.dev only exposes relative upload dates on its Versions pages ("7 days ago"), so those are recorded as relative. Where the GitHub/pub.dev API gave an absolute date, it is shown as a date. Anything I could not confirm from a fetched primary source is marked **UNVERIFIED**.

---

## A. Drawnix and Plait

### Sources
- https://github.com/plait-board/drawnix (README)
- https://api.github.com/repos/plait-board/drawnix
- https://raw.githubusercontent.com/plait-board/drawnix/develop/package.json
- https://github.com/worktile/plait (README)
- https://api.github.com/repos/worktile/plait
- https://raw.githubusercontent.com/worktile/plait/develop/package.json
- https://raw.githubusercontent.com/worktile/plait/develop/packages/core/package.json
- https://raw.githubusercontent.com/worktile/plait/develop/packages/mind/package.json
- https://raw.githubusercontent.com/worktile/plait/develop/packages/mind/src/interfaces/element.ts
- https://raw.githubusercontent.com/worktile/plait/develop/packages/core/src/interfaces/board.ts

### Facts
| Item | Drawnix | Plait |
|---|---|---|
| License | MIT (README and GitHub API `spdx_id: MIT`; root `package.json` `license: MIT`) | MIT (README, GitHub API, `@plait/core` and `@plait/mind` package.json `license: MIT`) |
| Last commit seen | `pushed_at` 2026-12-09 | `pushed_at` 2026-12-11 |
| Stars / open issues | 15,170 / 41 | 707 / 25 |
| Version | root `0.0.2` (private workspace); depends on `@plait/*` `^0.94.0` | `@plait/*` `0.94.1` |
| Language | TypeScript | TypeScript |
| Platforms | Browser only (web app at drawnix.com, Docker image) | Browser only (topics: "browser", "angular") |

### Architecture
- **Rendering: SVG, not Canvas 2D.** `PlaitBoard.getHost()` returns an `SVGSVGElement`, and the board has layered SVG hosts (lower, element, upper, top, active) plus a `RoughSVG` instance (`board.ts`). Hand-drawn style comes from `roughjs`. Text uses Slate (rich text) rendered into the DOM. So the render layer is SVG + DOM.
- **Framework split.** Plait core is described as "does not rely on any frontend UI framework", with view-layer packages for Angular (`@plait/angular-board`, `@plait/angular-text`) and React (`@plait/react-board`, `@plait/react-text`). The Plait monorepo itself builds with Angular 22 (`ng-packagr`, `@angular/*` in root `package.json`). Drawnix uses React 19.2, Slate, `@floating-ui/react`, `localforage`, `browser-fs-access`.
- **Packages:** `@plait/core`, `common`, `text-plugins`, `mind`, `draw`, `flow`, `graph-viz`, `layouts`, plus the Angular/React view packages.
- **Plugin architecture:** Slate-inspired. The board is wrapped by plugin functions (for example `withMind`) that override board methods (`apply`, `onChange`, pointer handlers). Data changes go through operations and `immer` (`@plait/core` peer dependency `immer ^10`, `is-hotkey ^0.2`; dependencies `roughjs`, `points-on-curve`).
- **Data model (`@plait/mind`, `element.ts`):** `MindElement<T = BaseData>` has `type: 'mind_child' | 'mind' | 'mindmap'`, `children: MindElement[]`, `data: T` (holds `topic` rich text, optional `emojis`, `image`). Root `PlaitMind` adds `points: Point[]`. Style fields: `fill`, `strokeColor`, `strokeWidth`, `strokeStyle`, `shape` (`round-rectangle` | `underline`), `branchColor`, `branchWidth`, `branchShape` (`bight` | `polyline`). Layout fields: `layout`, `isCollapsed`, `rightNodeCount`, `manualWidth`, `start`, `end`. Edges are implicit (parent/child) and drawn from branch style; cross-links are not part of `@plait/mind` (the `@plait/draw` plugin has connectors, which are a separate element type).
- **Mind layouts:** logical, standard, indented (README). Layout algorithm is in `@plait/layouts`.
- **Features (Drawnix README):** PNG and `.drawnix` JSON export, Markdown-to-mind-map, Mermaid-to-flowchart, undo/redo, mobile adaptation, autosave in browser storage.
- **Dependency tree:** Angular 22, RxJS, zone.js (Plait build/Angular view); React 19, Slate, roughjs, floating-ui, localforage (Drawnix). Heavy for embedding.

### Reuse outside a browser
- Core layout code (`@plait/layouts`) and data types are plain TypeScript, but they are tied to DOM/SVG types and to Plait's `WeakMap`-based node bookkeeping. **No evidence of a non-browser renderer.** Verified: renderer is SVG-based. **UNVERIFIED:** whether `@plait/layouts` runs without DOM globals (I did not read its source).
- A Flutter app could only use it through a WebView (bundle of Drawnix or Plait + Angular/React) or by porting the layout algorithm to Dart.

### Verdict
- License fits ADR-0018 (MIT, both repos).
- Good as a **reference** for layout algorithms, data model and plugin design. **Not suitable for direct reuse** in a pure-Dart domain layer. Embedding in a WebView is possible but the dependency footprint (React 19 or Angular 22, Slate) is the largest of the three JS options. Drawnix is a whiteboard app and the mind map is one plugin among many.
- Maintenance is active (commits within days). Note Drawnix root version is `0.0.2` and the README says a "Dawn" release is still coming.

---

## B. Mind Elixir

### Sources
- https://github.com/ssshooter/mind-elixir-core (README)
- https://raw.githubusercontent.com/SSShooter/mind-elixir-core/master/readme.md
- https://raw.githubusercontent.com/SSShooter/mind-elixir-core/master/package.json
- https://raw.githubusercontent.com/SSShooter/mind-elixir-core/master/src/types/index.ts
- https://api.github.com/repos/ssshooter/mind-elixir-core
- https://api.github.com/repos/SSShooter/mind-elixir-core/releases?per_page=3

### Facts
- **License:** MIT (`package.json` `license: MIT`; GitHub API `spdx_id: MIT`).
- **Maintenance:** latest release `v6.0.3` published 2026-11-17 (previous: v6.0.2 on 2026-11-16, v6.0.1 on 2026-11-13). `pushed_at` 2026-11-22. 3,220 stars, 421 forks, 9 open issues. Single main maintainer (user account SSShooter). Active.
- **Platforms:** browser only (keyword `dom`; ES module `type: module`). Runs in any WebView.
- **Runtime dependencies:** none declared in `package.json` (only `devDependencies`). Small footprint. Optional add-ons: `@mind-elixir/export-mindmap` (PNG export; **adds a Mind Elixir watermark by default**, disable with `watermarkEnabled: false`), `@mind-elixir/export-xmind`, `@mind-elixir/export-html`, node-menu, Mermaid and SVG exporters.
- **Rendering:** DOM nodes (HTML `<me-tpc>`-style topic elements, styled with CSS variables) with SVG paths for branch lines. `Options` has `generateMainBranch` / `generateSubBranch` returning SVG path strings. Not Canvas.
- **Data model (`NodeObj`):** `topic: string`, `id: string`, `style?` (`fontSize`, `fontFamily`, `color`, `background`, `fontWeight`, `width`, `border`, `textDecoration`), `children?`, `tags?` (string or `{text, style, className}`), `icons?` (string[]), `hyperLink?`, `expanded?`, `direction?` (0 left, 1 right), `image?` (`url`, `width`, `height`, `fit`), `branchColor?`, `parent?` (set programmatically), `dangerouslySetInnerHTML?`, `note?`, `metadata?` (generic). Map wrapper `MindElixirData`: `nodeData`, `arrows?` (cross links), `summaries?`, `direction?`, `theme?`, `compact?`, `meta?`.
- **Public API (from README and types):** `new MindElixir(options)`, `mind.init(data)`, `mind.refresh(data)`, `mind.getData()`, `mind.getDataString()`, `mind.install(plugin)`, `mind.changeTheme(theme)`, `MindElixir.new(topic)`, `MindElixir.E(id)`, `expandNode`, `expandNodeAll`. Operation methods (addChild, insertSibling, removeNode, moveNode, etc.) are listed in `Operations`.
- **Options:** `direction`, `editable`, `contextMenu`, `toolBar`, `keypress`, `mouseSelectionButton`, `before` (guards), `theme`, `scaleMin`/`scaleMax`, `markdown` (user-supplied parser), `imageProxy`, `pasteHandler`, `mobileMultiSelect`, `rtl`, `compact`, `alignment`.
- **Layout:** fixed directional layouts via `direction` (left, right, both sides; value 3 exists in the type but the README does not name it). **UNVERIFIED:** exact layout set and whether the algorithm is reusable outside the DOM. Layout depends on measured DOM sizes, so it is not a pure function.
- **Plugins:** `mind.install(plugin)`; ecosystem plugins listed in README.
- **Event bus:** `mind.bus.addListener('operation', ...)` (names: `insertSibling`, `addChild`, `removeNode`, `beginEdit`, `finishEdit`, `moveNode`) and `'selectNodes'`.
- **Undo/redo:** yes ("Complete operation history"; option `allowUndo`). Implementation details **UNVERIFIED**.
- **Touch:** README says "Touch events for mobile devices"; option `mobileMultiSelect`. Quality on Android WebView **UNVERIFIED**.
- **Keyboard:** shortcuts documented at https://docs.mind-elixir.com/docs/guides/shortcuts (not fetched).
- **Import/export:** native JSON; Markdown rendering of labels only if you supply a parser; plaintext/outliner converter modules exported (`mind-elixir/plaintextConverter`, `mind-elixir/outliner`); XMind, HTML, Mermaid via separate packages. No OPML or FreeMind in the README.

### Verdict
- License fits (MIT). Best-maintained and smallest of the JS candidates; zero runtime deps. The data model (tree + `arrows` + `summaries` + `meta`) is a useful reference for our domain model.
- Still a browser DOM component. For Flutter it means a WebView on Windows (WebView2) and Android. It cannot live in the pure-Dart domain layer. Data ownership stays ours if we keep our own domain model and only exchange JSON with the view.

---

## C. Simple Mind Map (wanglin2/mind-map)

### Sources
- https://github.com/wanglin2/mind-map
- https://raw.githubusercontent.com/wanglin2/mind-map/main/README.md and `README_EN.md`
- https://raw.githubusercontent.com/wanglin2/mind-map/main/README_MORE_EN.md
- https://raw.githubusercontent.com/wanglin2/mind-map/main/LICENSE
- https://raw.githubusercontent.com/wanglin2/mind-map/main/simple-mind-map/package.json
- https://api.github.com/repos/wanglin2/mind-map and `/commits?per_page=5`
- https://api.github.com/repos/wanglin2/mind-map/contents/simple-mind-map/src/parse
- https://raw.githubusercontent.com/wanglin2/mind-map/main/web/src/pages/Edit/components/Import.vue

### License (needs an owner decision)
- `LICENSE` file: plain MIT text, "Copyright (c) 2021-2023 The MindMap Team". GitHub API and `simple-mind-map/package.json` say MIT.
- **Extra attribution requirement.** `README_MORE_EN.md` says: "MIT. Commercial use is permitted freely as long as the `simple-mind-map` copyright notice and attribution are retained. If you ... wish to remove these requirements, please contact the author (WeChat) for a paid option to remove them," and suggests showing in an About/Help/Open Source Notice page: "The mind map feature of this product is developed based on the SimpleMindMap project..." This is stated as a condition in the README, not in the LICENSE file. MIT already requires keeping the copyright notice, so this may be only a restatement, but the "paid option to remove" wording suggests the author wants more visible attribution than MIT strictly requires. Treat as **ambiguous: needs an owner decision** under ADR-0018.
- The closed-source client and plugins (Obsidian, uTools) are **not open source** and not licensed for reuse.

### Core library vs closed client
- Repo contains the open JS library `simple-mind-map` (npm, version `0.14.0-fix.3`) and a Vue 2 + ElementUI web app. The README says the client and plugin code is closed source.
- The library is **SVG-based** (`@svgdotjs/svg.js 3.2.0`).
- Runtime dependencies in `simple-mind-map/package.json`: `@svgdotjs/svg.js`, `deepmerge`, `eventemitter3`, `jszip`, `katex`, `mdast-util-from-markdown`, `pdf-lib`, `quill`, `tern`, `uuid`, `ws`, `xml-js`, `y-webrtc`, `yjs`. Large, though most are used by optional plugins.

### Data model
- Tree of `{ data: { text, ... }, children: [] }` (`README_MORE_EN.md` quick start). Extra node fields (image, icon, hyperlink, note, tag, generalization/summary, associative lines) are stored in `data`. **UNVERIFIED:** exact field list (I did not read the docs site).
- Explicitly not supported: multiple root nodes (free nodes) and adding nodes after a summary node.

### Layouts
- Logical structure (left/right), mind map, organization chart, catalog organization chart, timeline (horizontal/vertical), fishbone. The mind map layout is also offered as a "MindMapLayoutPro" plugin.

### Import / export
- Library parse folder contains only `xmind.js`, `markdown.js`, `markdownTo.js`, `toMarkdown.js`, `toTxt.js`. Library README: export `json, png, svg, pdf, markdown, xmind, txt`; import `json, xmind, markdown`.
- **FreeMind import/export and Xlsx/Mermaid/HTML appear only in the closed client's feature list**, not in the open library. OPML is not mentioned anywhere.

### Maintenance status
- Chinese README: library/web code "目前已停止维护" (**currently stopped maintenance**). English README: "currently in low-maintenance status". `README_MORE_EN.md` also says no development support (including paid) is currently provided.
- Commits still land but are rare and unlabelled ("update"): latest 2026-11-25, before that 2026-07-07 and 2026-07-05. 127 open issues, 13,202 stars, 1,707 forks.
- Closed client is "actively maintained", so the author's effort has moved to the closed product.

### Verdict
- License: ambiguous (MIT file plus attribution request). Maintenance: author announced stop/low maintenance of the open library. Heavy dependency list. Use only as a **feature reference** (layout list, plugin split, XMind/Markdown parsers). Do not adopt as a base.

---

## D. Flutter / Dart packages (pub.dev)

Sources per package: `https://pub.dev/api/packages/<name>/score` (license, platform tags, likes, points, 30-day downloads), `https://pub.dev/packages/<name>/versions` (upload dates, relative), and `https://pub.dev/api/packages/<name>` where full dates were available. Windows/Android values come from the `platform:*` tags. Search: https://pub.dev/api/search?q=mindmap and `?q=mind+map`.

| Package | License | Latest / last publish | Win | Android | Likes / 30-day downloads / points | Fit |
|---|---|---|---|---|---|---|
| `graphview` | MIT | 1.5.1, 2025-10-17 | yes | yes | 518 / 50,413 / 130 of 160 | Tree and graph layout widgets (Buchheim-Walker tree, Fruchterman-Reingold, layered). Description mentions Tree, Directed, Layered. Deps: `collection` only. Good candidate to study or use for tree layout; verify it handles our node sizes and editing. Last release is 14 months old. |
| `flutter_graph_view` | Apache-2.0 | 2.1.0, 2025-12-16 | yes | yes | 93 / 2,288 / 150 | Force-directed graph widget (depends on `vector_math`; old versions used `flame`). Not a tree/mind map layout. Weak fit. |
| `InteractiveViewer` (Flutter SDK) | BSD-3-Clause (Flutter SDK) | ships with SDK | yes | yes | n/a | Built-in pan/zoom container with `TransformationController`, `minScale`/`maxScale`, `boundaryMargin`, and a `.builder` constructor for viewing subsets. Good canvas viewport for a custom-painted or widget-based map. Source: https://api.flutter.dev/flutter/widgets/InteractiveViewer-class.html. License of Flutter itself (BSD-3) is from general knowledge, **UNVERIFIED** in this session. |
| `vector_math` | BSD-3-Clause | 2.4.4, 46 days ago | yes | yes | 382 / 14.85M / 150 | Matrix/vector math, pure Dart; already a transitive Flutter dependency. Useful for transforms and hit-testing. |
| `two_dimensional_scrollables` | BSD-3-Clause | 0.5.8, 11 hours ago | yes | yes | 494 / 322,193 / 150 | `TableView`/`TreeView` 2D scroll widgets (flutter.dev). Not a mind map canvas. Weak fit; version is `0.x` (pre-1.0). |
| `flutter_svg` | MIT | 2.6.0, 11 hours ago | yes | yes | 5,944 / 7.48M / 160 | Renders SVG into widgets; **import/display only, not export**. Useful to show exported SVG or icons. Flutter Favorite. |
| `pdf` (DavBfr/dart_pdf) | Apache-2.0 | 3.13.1, 2 months ago | yes | yes | 3,056 / 2.54M / 160 | Pure-Dart PDF writer. Fits PDF export. Works on both platforms. |
| `printing` | Apache-2.0 | 5.15.1, 2 months ago | yes | yes | 1,813 / 1.50M / 150 | Print/preview/share plugin built on `pdf`. Needed for printing or system share of PDFs, not for creating them. Platform plugin. |
| `xml` | MIT | 7.2.0, 7 days ago | yes | yes | 449 / 21.1M / 150 | Pure-Dart XML DOM, SAX and builder. Fits OPML and FreeMind import/export. Also usable to emit simple SVG strings. |

### Mind map related packages (search results)
Search returned: `mind_map`, `flutter_mind_map`, `reactive_mind_map`, `mind_map_flutter`, `teno_mindmap`, `mindmap_editor`, plus unrelated results (`graphview` appears at rank 8).

| Package | License | Last publish | Win | Android | Likes / 30-day dl / points | Notes |
|---|---|---|---|---|---|---|
| `mind_map` | MIT | 1.0.5, 2024-10-07 | yes | yes | 40 / 294 / 150 | Flutter-only deps; "helps users create mind trees"; no update in 2 years. |
| `flutter_mind_map` | MIT | 1.1.2, 9 months ago (37 versions in 15 months, then paused) | yes | yes (no web tag) | 16 / 259 / 150 | Rapid early releases, now idle. |
| `reactive_mind_map` | MIT | 1.2.2, 17 months ago | yes | yes | 19 / 167 / 140 | Topics: mind-map, interactive widget. Not updated in over a year. |
| `mind_map_flutter` | MIT | 1.1.1, 2026-02-11 | yes | yes | 3 / 70 / 150 | Claims drag-and-drop, undo/redo, themes, PNG/JSON export. Deps: `url_launcher`, `uuid`, `web`. Tiny community, unverified uploader. |
| `teno_mindmap` | MIT | 0.0.2, 2025-07-12 | yes | yes | 1 / 21 / 140 | Pulls in `flutter_bloc`, `freezed`, `star_menu`, `intl`. Pre-release. |
| `mindmap_editor` | MIT | 0.0.1, 21 months ago | yes | yes | 0 / 19 / 120 | Single 0.0.1 release. |

**Assessment.** No pub.dev package is a mature, maintained mind map engine plus editor. All are MIT and tiny (largest: 518 likes for `graphview`, which is a generic graph widget; mind-map-specific packages have at most 40 likes). Nothing handles layouts, editing, undo, import/export together. They are useful as design references only. `graphview` is the only established layout dependency; the layout core can also be written directly in Dart.

**Platform note.** The `platform:*` tags show what the package declares or what pub.dev's analysis detected; they do not prove runtime behaviour on Windows. **UNVERIFIED:** actual behaviour of each package on Windows desktop.

---

## E. Format references (minimal import/export structure)

Sources fetched: FreeMind wiki https://freemind.sourceforge.io/wiki/index.php/File_format and Wikipedia https://en.wikipedia.org/wiki/OPML. The official OPML 2.0 spec (https://opml.org/spec2.opml, https://opml.org/spec2.html) renders its content with JavaScript, so the fetch returned only the page menu. The FreeMind schema URL (`freemind.xsd`) returned 404. Items marked **UNVERIFIED** below come from general knowledge and should be checked against the spec before the adapters are written.

### OPML 2.0
- Verified (Wikipedia): root `<opml version="...">` with exactly one `<head>` and one `<body>`. `<body>` has at least one `<outline>`. `<outline>` can nest, can carry any attributes, common ones are `text` and `type`. `<head>` may include `title`, `dateCreated`, `dateModified` (RFC 822), `ownerName`, `ownerEmail`, `expansionState` (comma-separated line numbers), `vertScrollState`, `windowTop/Left/Bottom/Right`. Processors may ignore head children. Interoperability beyond this depends on convention.
- **UNVERIFIED (from memory of spec):** `text` is required on every outline in OPML 2.0; `_note` is a common convention for notes (not in the spec's required set); `isComment` and `isBreakpoint` are optional booleans.
- Minimal export:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<opml version="2.0">
  <head><title>Map title</title></head>
  <body>
    <outline text="Root">
      <outline text="Child A"/>
      <outline text="Child B"><outline text="Grandchild"/></outline>
    </outline>
  </body>
</opml>
```
- Mapping: one `outline` per node, `text` = node title, nesting = children. Multiple top-level outlines are possible, so import must either pick one root or wrap them under a synthetic root. Collapsed state: no per-node attribute in the spec, only the lossy `expansionState`. Cross links, styles and positions have no representation; they would be dropped or put in custom attributes.

### FreeMind `.mm`
- Verified (FreeMind wiki, element list for 0.7.1): root `map` with `version`; `node` (parent `map` or `node`) with `id`, `text`, `link`, `folded`, `color`, `position` (left or right, only for children of the root); child elements `edge` (`style`, `color`, `width`), `font` (`name`, `size`, `bold`, `italic`), `icon` (`builtin`), `cloud` (`color`), `arrowlink` (`color`, `destination` = id of the target node, `startarrow`, `endarrow`, `startinclination`, `endinclination`). FreeMind writes no XML declaration and ignores one on read. A schema exists (`freemind.xsd`, extensions in 0.9.0 not documented on the wiki).
- **UNVERIFIED:** current FreeMind (0.9 and later) and Freeplane write attributes in upper case (`TEXT`, `ID`, `FOLDED`, `POSITION`, `LINK`, `DESTINATION`) while the wiki lists them in lower case. A tolerant reader should match case-insensitively.
- **UNVERIFIED:** `<richcontent TYPE="NODE">` (or `TYPE="NOTE"` for notes) holds an embedded HTML document (`<html><head/><body>...</body></html>`) used when a node has rich text. When `richcontent TYPE="NODE"` exists, the `TEXT` attribute may be absent, so the reader should fall back to the plain text of that HTML body.
- Minimal export:
```xml
<map version="1.0.1">
  <node ID="ID_1" TEXT="Root">
    <node ID="ID_2" TEXT="Child A" POSITION="right"/>
    <node ID="ID_3" TEXT="Child B" POSITION="left" FOLDED="true">
      <node ID="ID_4" TEXT="Grandchild"/>
      <arrowlink DESTINATION="ID_2"/>
    </node>
  </node>
</map>
```
- Mapping: node `TEXT` = title; nesting = children; `FOLDED` = collapsed; `POSITION` = side of root; `arrowlink` with `DESTINATION` = cross link to node id (needs stable node ids on export; resolve after the full tree is read on import). Style, icons and clouds can be ignored on first version.

### Markdown outline convention
Conventions in common use (this is a convention, not a standard, and I did not fetch a spec):
- Headings `#`, `##`, ... define depth, and/or nested bullet lists (`-`, `*`, `+`, or `1.`) indented by 2 or 4 spaces or a tab.
- Simplest round-trip form: single `#` title line as root, then a nested `-` list.
```markdown
# Root
- Child A
- Child B
  - Grandchild
```
- Import rules to pin down: pick indentation unit from the first indented line; treat the first `#` line as root, else synthesize a root from the file name; headings and list items can be mixed (list items under a heading become its children); paragraphs under an item become a note. Export is lossy (no cross links, styles); cross links could be written as an extension line or ignored.
- Reference: Simple Mind Map's library has `markdownTo.js` / `toMarkdown.js` (https://github.com/wanglin2/mind-map/tree/main/simple-mind-map/src/parse) and Drawnix has `@plait-board/markdown-to-drawnix` (dependency in its package.json); both can be read for edge cases.

### Minimal domain contract for adapters
- Node: stable `id`, `title` (plain text), ordered `children`, optional `collapsed`, optional `note`. Map: single `root`, optional `crossLinks` (`fromId`, `toId`), optional `side` per root child.
- Import adapters build this tree and generate ids; export adapters write tree + selected optional fields. Unknown fields are dropped and reported.

---

## Comparison across three approaches

Scale: 1 (poor) to 5 (good), for our context (Flutter, Windows + Android, local-first, pure-Dart domain layer). These are judgements, not measurements; items depending on **UNVERIFIED** facts are noted.

Approaches:
1. **Reuse/adapt an existing engine**: port or fork code (for example Plait's layout code, Mind Elixir's model/logic) into our Dart code or app.
2. **JS engine in a WebView**: embed Mind Elixir (or Drawnix/Plait) in `webview_flutter`/WebView2 and talk to it over a JS bridge.
3. **Native Dart/Flutter engine**: our own tree layout + `CustomPaint`/widgets + `InteractiveViewer`, with `xml`, `pdf`, optionally `graphview`.

| Criterion | (1) Reuse/adapt (port) | (2) JS engine in WebView | (3) Native Dart/Flutter |
|---|---|---|---|
| License | 4. Candidates are MIT (Plait, Drawnix, Mind Elixir). Simple Mind Map is ambiguous (attribution request). Porting needs notices kept. | 4. Mind Elixir MIT with no runtime deps. Drawnix/Plait MIT but many transitive deps to audit. | 5. Our own code; dependencies are MIT/BSD/Apache. |
| Maintenance (upstream) | 3. Plait and Mind Elixir active; a port diverges from upstream and we maintain it. Simple Mind Map is winding down. | 4. Mind Elixir releases weekly or faster (v6.0.1 to v6.0.3 within 5 days in Nov 2026). Upstream risk: single maintainer. | 3. We own all maintenance. Existing Dart mind map packages are mostly idle. |
| Windows support | 4. Dart code runs natively. | 3. Needs WebView2 runtime (Windows). **UNVERIFIED:** `webview_flutter` Windows story and packaging; would need a Windows WebView package. | 5. Flutter desktop is first class. |
| Android support | 4. | 4. Android WebView is available. Touch quality in Mind Elixir **UNVERIFIED** on Android WebView. | 5. |
| Performance | 4. Native layout; rendering is ours. | 3. Two runtimes and a JS bridge; DOM-based rendering for large maps; keyboard focus and IME across the bridge can be rough. | 4. `CustomPaint` plus viewport culling scales well, but we must build the culling. |
| Touch / keyboard | 3. Ported logic still needs our own gesture layer. | 3. Mind Elixir has touch events and shortcuts; behaviour inside a WebView, with Flutter owning focus, is **UNVERIFIED**. | 4. Flutter gestures, `Shortcuts`/`Actions`, and desktop keyboard are first class; work to build. |
| Extensibility | 3. Free to modify once ported. | 2. Limited to what the JS API exposes and bridge calls. | 5. Full control. |
| Data ownership | 5. Our model. | 3. Our model can be kept in Dart with JSON sync, but then there are two copies of state (Dart and JS) and sync/undo conflicts. | 5. Single source of truth in the pure-Dart domain layer. |
| Integration complexity | 2. Porting TypeScript to Dart (Plait's layouts depend on DOM-oriented structures; port effort **UNVERIFIED**). | 3. Fast to first demo; complexity grows with the bridge, offline asset bundling, and platform quirks. | 3. Most code to write up front (layout, hit-testing, editing, undo), but no bridge. |
| Long-term maintainability | 3. Forked logic with no upstream sync. | 2. Depends on JS bundle versions, WebView behaviour per OS, and dual-language debugging. | 4. One language, testable pure-Dart domain, consistent with the stated architecture. |
| Dependency footprint | 3. Small if only layout code is ported. | 2. WebView plugin, WebView2 runtime on Windows, JS bundle (Mind Elixir has no runtime deps; Drawnix/Plait add React or Angular). | 4. Flutter SDK plus small pure-Dart packages (`xml`, `pdf`, `vector_math`). |
| **Total (11 criteria, max 55)** | **38** | **33** | **47** |

### Recommendation
Approach 3 (native Dart/Flutter) fits the stated constraints best: pure-Dart domain layer, local-first, Windows + Android, one source of truth. Use Mind Elixir's data model (`nodeData`, `arrows`, `summaries`, `meta`) and Plait's layout types (logical, standard, indented; branch shapes) as references. Use `InteractiveViewer`, `vector_math`, `xml` (OPML/FreeMind), `pdf` (+ `printing` if printing is needed), and consider `graphview` only if its tree layout meets requirements after a prototype. Approach 2 is the fastest route to a demo if time-to-first-version matters more than long-term control, with Mind Elixir as the only reasonable engine for it. Do not adopt Simple Mind Map (maintenance stopped, ambiguous attribution terms) or Drawnix/Plait as a base.

### Facts I could not verify
- Whether `@plait/layouts` works without DOM globals, and port effort for it.
- Mind Elixir: exact layout algorithm set, undo/redo internals, touch quality on Android WebView, shortcut list (docs site not fetched).
- Simple Mind Map: exact `data` field list and associative line/summary storage format (docs site not fetched).
- OPML 2.0 spec details beyond Wikipedia's summary (spec page is JavaScript-rendered); FreeMind `richcontent` structure and upper-case attribute names (schema 404); the Markdown outline convention (no spec).
- Windows runtime behaviour of any pub.dev package (only `platform:*` tags were checked), and the BSD-3 license of the Flutter SDK `InteractiveViewer` (general knowledge).
- Exact absolute upload dates for packages where pub.dev only showed relative dates (`vector_math`, `two_dimensional_scrollables`, `flutter_svg`, `pdf`, `printing`, `xml`, `flutter_mind_map`, `reactive_mind_map`, `mindmap_editor`).
- Weights in the comparison table are my judgement, not measured benchmarks.
