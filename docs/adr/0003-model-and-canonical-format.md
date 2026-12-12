# ADR-0003: The model, its rules, and one canonical, versioned JSON format

- Status: Accepted
- Date: 2026-12-12
- Related: LifeFlow ADR-0066 (a document is one record with one deterministic body), ADR-0009 (stable ids)

## Decision
1. **Model** (`lib/src/model`), immutable values:
   - `MindMap`: id, title, description, root id, nodes by id, relationships by id, `LayoutConfiguration`, `MindMapTheme`, optional `createdAt`/`updatedAt` (standalone files; a host keeps its own), `extensions` (host or future JSON, kept verbatim).
   - `MindMapNode`: id, parent id (null only for the root), order key, text, notes, `NodeStyle`, tags (sorted, unique), `ResourceReference`s (unique by kind and id), metadata (string to string, for extensions such as attachments, images, audio, presentation order).
   - `MindMapRelationship`: id, source, target, type (`a-z0-9_-`), label, `RelationshipStyle`. Separate from the tree; may cross branches.
   - `ResourceReference`: kind, id, the title it had when linked. Resolution and authorization are the host's.
   - `MindMapViewState`: zoom, pan, selection, collapsed, editing, focus, panel. **Not content**: never in the canonical text, never an edit.
   - Children are derived (parent id + order key, ties by id), so a node cannot be listed under two parents.
2. **Rules** (`validateMindMap`, stable issue codes): one root without a parent; every other node reachable from the root (no cycle, no orphan); keys agree with ids; ids are 1–64 of `A-Za-z0-9_.:-`; order keys well formed; relationships join two different existing nodes; sizes within `MindMapLimits` (defaults: 20 000 nodes, 256 levels, 5 000 characters of text, 50 000 of notes, 10 000 relationships).
3. **Order keys**: fractional base-62 strings; a move rewrites one node; appending grows a key by one character every ~30 appends; bulk inserts use balanced keys.
4. **Canonical text** (`MindMapCodec`): `{"format":"lifeflow-mindmap","formatVersion":1,...}` with the tree nested under `root` (children sorted by key, then id), relationships sorted by id, fields in a fixed order, defaults and empty values left out, extension keys sorted. Equal content gives equal bytes (property-tested over random maps), so a host can tell "nothing changed" by comparing texts.
5. **Strict reading**: unknown fields, wrong types, duplicate ids, a broken rule: `MindMapFormatException`, nothing returned. A newer `formatVersion`: `UnsupportedMindMapVersion`, nothing read in part. An invalid map is never written (`encode` throws).
6. **Versions**: `MindMapMigration(from, upgrade)` steps on the JSON, run in order up to the current version before parsing. Version 1 is the first; the pipeline is tested with synthetic steps.

## Why a nested tree in the file
A nested tree cannot express a cycle, a second parent or an orphan, so a hand-edited or damaged file fails on its shape, not later. Node order keys stay in the file because hosts merge on them.

## Consequences
- Timestamps in the file are optional, so LifeFlow can store bodies without them and "nothing changed" stays a byte comparison.
- Metadata values are strings; richer extension data (an attachment's hash, size and type) is encoded by the extension (for example JSON in one entry).
