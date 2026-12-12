# ADR-0004: Every change is an invertible Edit; concurrent values merge node by node

- Status: Accepted
- Date: 2026-12-12
- Related: LifeFlow ADR-0011 (one mutation path), ADR-0015 (per-type conflict resolution, no global last-write-wins), ADR-0069 (document conflicts keep both)

## Decision
1. **Edit**: a list of changes, each an item `before` and `after` (node, relationship, map properties). `applyEdit` checks that every `before` is what the map holds now (else `EditConflict`, nothing applied), applies all changes, then checks the tree rules around what changed (a full validation on request). The inverse swaps before and after, so undo is exact by construction.
2. **Commands** (`MindMapCommands`) compute edits and refuse with `EditRejected(code, message)`: add child/sibling, insert a branch, set text/notes/style/tags/references/metadata, delete (subtree, or the node alone with its children taking its place), move (never under itself), reorder, promote, demote, duplicate (node or branch, with the links inside the branch), relationships, title, description, layout, theme. Deleting a node removes the relationships that touch it in the same edit, so undo restores them.
3. **Session** (`MindMapSession`): the current value and an `EditHistory` (200 by default). A host listens to it; LifeFlow turns each change into one gateway command.
4. **Diff** (`diffMaps`): the edit from one value to another (revision restore previews, AI proposals, merges).
5. **Merge** (`mergeMindMaps(base, a, b, prefer:)`): three-way, by id.
   - Changed on one side: that change. Changed on both: field by field (text, notes, style, position, tags as sets, references and metadata by key); a field changed differently on both takes the `prefer` side, and the other value is returned as a `MergeConflict`.
   - Deleted on one side and changed on the other: kept (an edit is never dropped by a merge).
   - Then a deterministic repair: orphans go under their nearest kept ancestor; loops made by two moves are broken at their smallest id (back to the base parent, else the root); relationships that lost an end are returned as conflicts.
   - `prefer` is the host's rule (LifeFlow: the newer change), so both devices compute the same map from the same pair (property-tested over random concurrent edits, both argument orders).

## Consequences
- Undo after a merge or `replaceMap` is not possible across the replacement (the history is cleared), which is the safe choice: old edits would conflict.
- `MergeConflict.other` holds every value not kept, so a host can show "changes to review" and nothing is silently lost; LifeFlow also keeps both whole versions as revisions.
- No CRDT and no real-time collaboration (out of scope, as for LifeFlow documents).
