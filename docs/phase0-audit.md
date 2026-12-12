# Phase 0: LifeFlow audit and baseline

Audited: `github.com/Dienvu1008/LifeFlow`, branch `main` at `807dfd3` ("Merge UX18"), cloned read-only on 2026-12-12. No LifeFlow file was changed.

## What exists (verified in code, not only in docs)
| Area | Where | Finding |
|---|---|---|
| Packages | `packages/{foundation,time_kernel,domain,application,infrastructure,ui,testing}`, `apps/lifeflow_app` | as documented; `application` is its own package (the brief's list matches) |
| Mutation path | `application/command.dart`, `infrastructure/command_gateway.dart` | `Command` envelope (operationId, actor, workspace, type, payload, expectedVersion, aiProvenance); `DriftCommandGateway`: dedupe, authorize before the domain, one transaction with version check, apply, audit, outbox, `changed_by` in shared spaces, event log, dedupe row; events after commit |
| Documents (the pattern for mind maps) | ADR-0066..0071, `document_command_handler.dart`, `application/documents.dart` | one record, deterministic body, one revision per save, "nothing changed" refused, restore revision, subtree trash/restore, links checked in the same workspace, unreadable bodies never written over |
| Record registry | `infrastructure/record_kinds.dart` | export, validation, restore, undo of restore and clean-install restore go through `recordKinds`; classification per kind (`kindClasses`); shared-space kinds; reference checks |
| Schema | `app_database.dart` | Drift, schema 27, additive migrations only, `recordSchemaVersion` for synced shapes |
| Sync and conflicts | `domain/sync_merge.dart`, ADR-0015, ADR-0069 | per-kind rules, no global last-writer-wins; values that give way become "Changes to review"; document `body` is one value with review; deterministic "newer" rule `_localWins` |
| Trash, archive, purge | ADR-0094 | `archivedAt`, `purgedAt`; purge blanks content, keeps the tombstone |
| Order keys and ids | `domain/order_key.dart`, `foundation/ids.dart` | fractional base-62 keys; UUID v7 |
| AI | `application/ai.dart`, ADR-0080..0082 | context builder, egress checkpoint (`checkAiEgress` is the only way to make a `CheckedAiRequest`), proposals approved per change, bound to versions, provenance in audit |
| Fitness functions | `tools/fitness` | FF-ARCH-01 (pure packages), 04 (ui isolation), 06/09 (atomic set, authorize first), 07 (licence inventory), 08 (AI egress), 10 (UI strings from ARB) |
| CI | `.github/workflows/ci.yml` | Dart 3 + Flutter 3.47.2; per-package analyze/test; fitness functions; Supabase contract tests |

## Baseline (run on this machine before any change, 2026-12-12, Flutter 3.47.2 / Dart 3.13.2, Windows)
| Step | Result |
|---|---|
| foundation: analyze + test | 18 passed |
| time_kernel: analyze + test | 94 passed |
| domain: analyze + test | 184 passed |
| application: analyze + test | 22 passed |
| infrastructure: `build_runner build`, analyze, test | 851 passed, 5 skipped |
| ui: `flutter analyze` + `flutter test` | no issues; 862 passed, 1 skipped (19 min) |
| apps/lifeflow_app: `flutter analyze` + `flutter test` | no issues; 73 passed, 2 skipped (10 min) |
| FF-ARCH-01, 04, 06+09, 08 | OK each |
| FF-ARCH-07 self-test and scan | OK: 176 shipped packages and libraries, all with accepted licences |
| FF-ARCH-10 | OK: 44 raw UI strings in 9 files, none above the baseline |

The app test `generate_app_icons_test` writes icon files into the working tree; that touched only the audit clone, never pushed.

Supabase contract tests (CI job `supabase-db`) need Docker and a local stack; not run here.

## Reusable for mind maps
- The document record pattern end to end (record, revisions, links, trash, sync, export, search).
- `recordKinds` (one place to register new kinds for export/restore/sync classification).
- Order keys (the engine has its own, same scheme, so it does not depend on LifeFlow).
- The AI proposal and approval machinery.

## Limits found
- `domain` may depend only on `foundation` and `time_kernel` (repository-structure.md §3), so a mind map merge rule in `domain/sync_merge.dart` needs a decision (ADR-0007 D3).
- Document merges keep one body and review the other; a structured body could merge better (the engine's `mergeMindMaps`).
- No WebView package in the stack (relevant to ADR-0001).

## Risks and open decisions
See ADR-0007 D1–D5 (licence of this repository, how LifeFlow consumes the packages, the `domain` dependency, navigation placement, the v28 migration).
