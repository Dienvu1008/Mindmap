# ADR-0001: A native Dart engine and Flutter editor, not a reused or WebView engine

- Status: Accepted (Phase 1)
- Date: 2026-12-12
- Evidence: [../research/candidates.md](../research/candidates.md) (sources, licences, dates); LifeFlow ADR-0018 (licence policy), ADR-0004 (modular monolith), ADR-0066 (a body format of our own)

## Context
LifeFlow needs a mind map editor that runs on Windows and Android, keeps its data in LifeFlow's own store and command path, and can be reused by other apps. The candidates were reviewed from primary sources (repositories, LICENSE files, package manifests, pub.dev) on 2026-12-12.

| Candidate | Licence | Maintenance | Runtime | Verdict |
|---|---|---|---|---|
| Drawnix (plait-board/drawnix) | MIT | active (push 2026-12-09) | browser; React 19, Slate | whiteboard app; mind map is one plugin; not reusable outside a browser |
| Plait (worktile/plait) | MIT | active (push 2026-12-11) | browser; SVG + DOM; Angular/React views | layout and plugin design worth reading; renderer is SVG/DOM |
| Mind Elixir | MIT | active (v6.0.3, 2026-11-17), one maintainer | browser; DOM + SVG; no runtime deps | best JS option; still a DOM component, layout needs measured DOM sizes |
| Simple Mind Map | MIT file plus a README request for visible attribution with a paid opt-out | author: open library "stopped maintenance" / "low-maintenance" | browser; svg.js + 13 deps | rejected: ambiguous terms, maintenance stopped |
| pub.dev mind map packages (mind_map, flutter_mind_map, reactive_mind_map, mind_map_flutter, teno_mindmap, mindmap_editor) | MIT | idle or tiny (≤ 40 likes) | Flutter | none covers layouts, editing, undo and import/export together |
| graphview | MIT | last release 2025-10-17 | Flutter | generic graph widget; its tree layout does not handle editing or our node sizes |

## Options
1. **Reuse or port an engine** (Plait's layouts, Mind Elixir's model) into Dart.
2. **A JS engine in a WebView** (Mind Elixir), talking to Dart over a bridge.
3. **A native Dart engine and Flutter editor.**

| Criterion | 1 Port | 2 WebView | 3 Native |
|---|---|---|---|
| Licence | MIT, notices kept | MIT; transitive JS deps to audit | own code; only `xml` (MIT, already shipped by LifeFlow) |
| Windows / Android | good | needs a WebView2 plugin on Windows (not in LifeFlow's stack); Android WebView touch quality unverified | first class (Flutter) |
| Data ownership | ours | two copies of state (Dart and JS), undo in two places | one value in pure Dart |
| Keyboard, IME, focus | ours to build | crosses the bridge; Vietnamese IME inside a WebView inside Flutter is a known weak spot | Flutter `TextField` (IME), `Focus`, raw pointers |
| Fit with LifeFlow | partial | poor: the command gateway, revisions and sync need the model in Dart anyway | the model is what the gateway stores |
| Long-term upkeep | a fork with no upstream | JS bundle, WebView quirks per OS, two languages | one language, testable headless |
| Footprint | small | WebView plugin + bundle | none new for the engine |

No WebView spike was run: option 2 fails on data ownership and on LifeFlow's single mutation path before performance matters, and the brief asks for a spike only if a WebView is adopted.

## Decision
Option 3. `mindmap_engine` (pure Dart) holds the model, rules, edits, serialization, layouts, search, import/export and AI proposal checking; `mindmap_flutter` holds the canvas and editor. Ideas taken, not code: Mind Elixir's map shape (tree + arrows + metadata), Plait's split of layouts from rendering, FreeMind's file format for import.

## Consequences
- Pro: one source of truth in Dart; every change is an `Edit` the host can store through its own command path; all behaviour is testable without a device.
- Pro: no new dependency for LifeFlow's engine side (`xml` 7.x is already in its licence inventory).
- Con: we write and maintain layouts, hit testing, gestures and export ourselves. Mitigated by property tests (no overlaps, no lost data) and benchmarks up to 5 000 nodes.
- Con: no vector PDF text (see ADR-0006).
