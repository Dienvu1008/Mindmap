# Licence and dependency report

Policy: LifeFlow ADR-0018 (accepted: MIT, Apache-2.0, BSD-2/3-Clause, MPL-2.0 with its condition; unknown licences rejected; enforced in LifeFlow by FF-ARCH-07).

## Runtime dependencies

| Package | Version resolved | Licence | Used by | Source checked | In LifeFlow's inventory |
|---|---|---|---|---|---|
| `xml` | 7.1.0 (constraint `^7.0.1`) | MIT | `mindmap_engine` (OPML, FreeMind) | pub.dev, LICENSE | yes, 7.0.1 |
| `petitparser` | 7.1.0 (via `xml`) | MIT | transitive | pub.dev | yes, 7.0.2 |
| `meta`, `collection` | via `xml` | BSD-3-Clause | transitive | Dart team | yes |
| Flutter SDK | 3.47.2 | BSD-3-Clause | `mindmap_flutter` | — | yes |


Development only: `test`, `lints`, `flutter_test`, `flutter_lints` (BSD-3-Clause, Dart/Flutter teams).

**No new dependency for LifeFlow.** When LifeFlow resolves `mindmap_engine` against its own lock file, `xml` resolves to the version LifeFlow already ships (7.0.1 satisfies `^7.0.1`).

## Rejected or not adopted
| Candidate | Licence | Reason |
|---|---|---|
| `pdf` 3.13.1 | Apache-2.0 | acceptable, but brings `barcode`, `bidi`, `path_parsing` that LifeFlow does not ship; a 60-line raster PDF writer covers the need (ADR-0006) |
| Simple Mind Map | MIT file, README asks for visible attribution with a paid opt-out | ambiguous terms; maintenance stopped (ADR-0001) |
| Drawnix / Plait / Mind Elixir | MIT | not adopted (browser-only; ADR-0001); no code copied |
| `graphview` | MIT | not needed |

## Code provenance
All code in this repository was written for it. No code was copied from the projects reviewed; their documented behaviour (FreeMind's file format, OPML 2.0, Markdown conventions) was implemented from the format descriptions.

## Open
- The licence of this repository itself (ADR-0002, ADR-0007 D1).
