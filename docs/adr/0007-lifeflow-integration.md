# ADR-0007: Mind maps in LifeFlow, as records like documents (Proposed)

- Status: **Proposed. Needs the owner's decisions D1–D5 before LifeFlow is changed** (they touch an irreversible migration, data compatibility and LifeFlow's dependency rules)
- Date: 2026-12-12
- Evidence (LifeFlow `main` at 807dfd3): ADR-0011 (one mutation path), ADR-0014 (atomic set), ADR-0015 (per-type merge), ADR-0018 (licences), ADR-0066..0071 (documents: record, store, commands, sync, spaces, links and search), ADR-0074 (export), ADR-0080..0082 (AI egress, approvals, provenance), ADR-0094 (archive, trash, purge); code: `command_gateway.dart`, `document_command_handler.dart`, `record_kinds.dart`, `app_database.dart` (schema 27), `domain/sync_merge.dart`, `application/documents.dart`, `application/ai.dart`, `tools/fitness/*`

## Context
LifeFlow already solved "a record whose content is one structured value" for documents: one row with a deterministic body, a revision at every save, links to tasks, events and goals checked in the same workspace, trash with its subtree, sync where both sides of a conflict stay as revisions, export with every record kind. A mind map is the same shape. The engine supplies what documents lack: a three-way merge by node id, so two devices editing different nodes both keep their work without a review item.

## Proposal
1. **Records** (schema v28, additive):
   - `mind_maps`: the shared syncable columns (ADR-0009: id, workspace, owner, version, created/updated/deleted, `changed_by`, `archived_at`, `purged_at`), `title`, `body` (the engine's canonical text), `parent_id` and `order_key` (maps listed like documents; optional, see D4).
   - `mind_map_revisions`: written once (as DOC-002/006): map id, map version, title, body, reason (`save`, `restore`, `conflict`, `ai`), device id.
   - `mind_map_links`: a node's `ResourceReference` to a LifeFlow item is **also** a link record (`<map>|<node>|<kind>:<id>`), so the item can show "used in mind map X" and the trash/purge rules of ADR-0094 can blank it. The body stays the source of truth; the handler rewrites the links of a map at each save.
   - Record kinds `mindMap`, `mindMapRevision`, `mindMapLink` added to `recordKinds`, `kindClasses` (`confidential`, `confidential`, `personal`, as documents), `sharedSpaceKinds`, `referableKinds`, `subjectOf`/`requiredRefsOf` (the revision needs its map; a link needs its map and its item). Export, restore, undo of a restore and the clean-install restore then handle them with no code of their own (that is what the registry is for).
2. **Commands** (`MindMapCommandHandler`, entity `mindMap`, through `DriftCommandGateway`):
   - `create`, `save` (title + body, one revision; "nothing changed" refused, the service answers success as for documents), `restoreRevision`, `move`, `trash` / `restore`, `purge` (blank title and body, tombstone kept, as ADR-0094), `archive` / `unarchive`.
   - The handler decodes the body with `MindMapCodec` (refuses malformed or newer bodies), re-encodes it (canonical bytes), checks each node reference of a kind LifeFlow resolves (`document`, `task`, `goal`, `event`, `vocabulary`, ...) is a live record **of the command's workspace** (as DOC-004), and writes the map, its revision, its links, audit, outbox, event and dedupe in the one gateway transaction (FF-ARCH-06), authorized before the domain (FF-ARCH-09).
   - Version checks are the gateway's (`expectedVersion`); a stale save returns `versionConflict` and the UI merges (5).
3. **Ports** (`application/mind_maps.dart`): `MindMapService` (the commands; failures returned, never thrown) and `MindMapQueries` (`watchList`, `mindMap(id)` with `isUnreadable` as documents, `revisions`, `revisionContent`, `trashed`, `mapsLinkedTo(kind, id)`, `resolveReferences(refs)` answering only for the shown workspace). The UI uses the engine's value types through `application`'s re-export (FF-ARCH-04 holds: no `domain` import in `ui`).
4. **UI** (`ui/src/mind_maps/`): a list destination beside Documents, and a page hosting `MindMapEditor` with:
   - `MindMapController(ids: <UUID v7 generator>)`; each `SessionChange` debounced into one `save` (as the document page's idle save, ADR-0066 C7), so undo/redo stays local and the gateway sees whole saves;
   - `onPickReference` from LifeFlow's search (the shown space only), `resolveReference` from `MindMapQueries.resolveReferences` (missing or not allowed shows "Not available", never the title of another workspace's item), `onOpenReference` through go_router;
   - `MindMapStrings` filled from the ARB files (FF-ARCH-10);
   - view state kept per device in local settings, never synced (ADR-0003 §1).
5. **Sync and conflicts.** In `domain/sync_merge.dart`, the kind `mindMap` merges field by field as documents, except `body`: `mergeMindMaps(base, local, remote, prefer: newer)` where "newer" is the existing `_localWins` rule (so both devices compute the same map). Each `MergeConflict` becomes a `SyncReview` (field `body:<node>:<field>`, the value not kept in `other`). The merged body is a new value, so the apply step writes a revision with reason `conflict`; both sides' own saves are already revisions (ADR-0069), so nothing can be lost even if the merge were wrong. A body that does not decode is never merged: the newer side is kept and the other becomes a whole-body review item (the current document rule).
6. **Search.** The body's text and notes go into a `mind_maps_fts` index through `search_pending` (as `documents_fts`, NFC, exact spelling, C4); a hit opens the map with the node selected (`MindMapController.search` + `reveal`).
7. **AI** (ADR-0080..0082, no second provider layer):
   - The context builder adds an item `mindMap:<id>` (confidential) whose text is `mindMapContextOutline(map, fromId: branch)`; the egress checkpoint decides it like a document.
   - The instructions add `mindMapProposalInstructions` and the task ("expand [x]", "summarize [x]", "suggest links").
   - The answer is parsed with `MindMapProposal.parse`, previewed with `preview(map, commands)` and shown with `showProposalPreview` (counts from `EditSummary`, the new and changed nodes, a warning for deletions), or inside LifeFlow's assistant page. Approval runs **one** `save` command with `expectedVersion` = the version the proposal was computed against (ADR-0012: stale means nothing is written) and `aiProvenance` set; the revision reason is `ai`.
   - "Branch to document", "nodes to flashcards", "nodes to tasks" are proposals of the existing document, vocabulary and task commands, built from `MarkdownOutlineFormat.exportBranch` and node texts; each runs only when approved.
8. **Fitness functions.** FF-ARCH-01 adds `mindmap_engine` to the scanned pure packages (if D2 = vendor) or checks `domain`'s pubspec allowlist (if git); FF-ARCH-07 lists `mindmap_engine` and `mindmap_flutter` with the licence chosen in D1; FF-ARCH-06/09 find the new handler; FF-ARCH-10 covers the new strings.

## Decisions for the owner
- **D1 Licence of the Mindmap repository** (ADR-0002): MIT or Apache-2.0 recommended, so FF-ARCH-07 accepts it and other apps can reuse the packages.
- **D2 How LifeFlow consumes the packages:** (a) git dependency pinned to a tag (recommended: one source, explicit upgrades); (b) vendored copy under `packages/` (simplest CI, two copies to keep in step).
- **D3 `domain` may depend on `mindmap_engine`** (pure Dart, no I/O; amends repository-structure.md §3 "domain depends only on foundation and time_kernel"). Needed for the merge rule (5) and the handler's checks. Alternative: put the body merge in `infrastructure` and keep `domain` unchanged (weaker: merge rules would live in two places).
- **D4 Where maps live in the navigation:** a destination of their own, or inside Documents as a document type. Recommended: their own destination, with `parent_id` kept so they can later nest under documents.
- **D5 Schema v28 migration.** Additive (three new tables, one FTS index); no existing row changes. Back-up: the existing pre-migration export (ADR-0025) is offered on first open, as for earlier versions.

## Consequences
- Mind maps get revisions, trash, purge, archive, spaces, sync, export/restore, search, audit and AI approval with the mechanisms LifeFlow already tests; no second persistence or mutation path.
- Every save is a whole body (as documents). A 5 000-node map is about 340 KB of JSON per revision (measured: 336 KB, see benchmarks); a thinning rule for old revisions may be needed later (the same open point as documents).
- Concurrent edits of different nodes merge without review; true conflicts keep the newer value, list the other as a review item and keep both bodies as revisions.
