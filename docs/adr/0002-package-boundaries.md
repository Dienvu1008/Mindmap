# ADR-0002: Two packages in their own repository; LifeFlow integrates through its own layers

- Status: Accepted for the packages; the LifeFlow side is Proposed in [ADR-0007](0007-lifeflow-integration.md)
- Date: 2026-12-12

## Context
The brief asks for a reusable engine and editor that run without LifeFlow, embedded into LifeFlow through explicit contracts. LifeFlow's rules (its repository-structure.md §3 and fitness functions FF-ARCH-01/04/06/09): `domain` depends only on `foundation` and `time_kernel`; `ui` never imports `infrastructure` or Drift; every mutation is a command through the gateway.

## Decision
1. **Repository.** The packages live in `github.com/Dienvu1008/Mindmap`:
   - `packages/mindmap_engine`: pure Dart. Dependencies: `xml` only. Never Flutter, `dart:ui`, Drift, Supabase, Riverpod or any LifeFlow package. Uses `dart:io` only in tests and the benchmark.
   - `packages/mindmap_flutter`: Flutter. Depends on `mindmap_engine` and the Flutter SDK only. No persistence, no state-management framework (a `ChangeNotifier` controller), no host types.
   - `example/`: a standalone app (Windows, Android) proving the packages need no LifeFlow.
2. **What the packages own:** the model, its rules and limits, commands that produce `Edit`s, undo/redo, the canonical format and its versions, merge of concurrent values, layouts, search, the view state, import/export adapters, the AI proposal format and its checks, the canvas and editor widgets.
3. **What a host owns:** storage, ids of its records, versions and timestamps of stored copies, authorization, workspaces, resolving and opening `ResourceReference`s, navigation, AI providers and egress policy, translations (`MindMapStrings`), and when to save.
4. **Contracts at the seam:**
   - `MindMapController.addEditListener` gives every change as a `SessionChange` (before, after, the `Edit`); `replaceMap` takes a value from elsewhere.
   - `MindMapCodec` text is the stored body; its bytes are stable for equal content.
   - `IdGenerator` lets the host choose ids (LifeFlow: UUID v7).
   - `ReferenceResolver`, `onPickReference`, `onOpenReference` keep resolution and navigation in the host.
   - `MindMapProposal` is data in, `ProposalPreview.edit` out; the engine never calls a model.

## Alternatives considered
- **Vendor the packages into LifeFlow's `packages/`.** Simpler builds, but couples releases and invites LifeFlow imports into the reusable code. Kept as a fallback (ADR-0007 asks the owner).
- **Put the engine inside LifeFlow's `domain`.** Rejected: the engine would follow LifeFlow's release and naming, and other apps could not use it.

## Consequences
- The engine's names avoid Flutter's (`BranchDirection`, `NodeBorderStyle`) so a host can import both without prefixes.
- LifeFlow must add the packages as git or path dependencies and list them in its licence inventory (`xml` is already listed).
- **Open: the licence of this repository.** It has no LICENSE file yet, so the code is the owner's with all rights reserved. Both repositories have the same owner, so LifeFlow may use it either way. Publishing the packages for other apps needs the owner to choose a licence (MIT or Apache-2.0 would match ADR-0018's accepted list); FF-ARCH-07 needs an inventory line with that SPDX id.
