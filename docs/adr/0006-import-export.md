# ADR-0006: Independent import/export adapters that report what they cannot carry

- Status: Accepted
- Date: 2026-12-12

## Decision
1. One adapter per format, each depending on the model only; the model knows no external format.

   | Format | Import | Export | Notes |
   |---|---|---|---|
   | Native JSON | yes | yes | lossless (`MindMapCodec`) |
   | OPML 2.0 | yes | yes | text, `_note`, `type="link"`+`url`; other outline attributes kept as `opml.*` metadata and written back; several top outlines go under one root |
   | Markdown outline | yes | yes | `#` root, nested `-` lists; reads other bullets, numbers, tabs, headings as levels, task boxes (metadata `md.task`), and keeps any other line as notes; escapes text that would read back as Markdown |
   | FreeMind `.mm` (and Freeplane) | yes | no (not asked) | text and rich text (as plain text), notes, folding, links (references), `arrowlink` and `#ID` links (relationships), colours, bold/italic, size, bubble/fork, icons (first known one as the node icon, all in metadata), attributes (metadata JSON) |
   | SVG | – | yes | vector, text as text, lines broken as on screen |
   | PNG | – | yes | the painter at 2× (longest side ≤ 8 192 px) |
   | PDF | – | yes | one page with the PNG-like raster (see 3) |

2. **Reporting.** Every import returns `ImportResult(map, collapsed, notes)` and every export `ExportResult(content, notes)`; a `FormatNote` has a level (`info`: kept in another form; `warning`: not kept), a stable code and a count. A file that cannot become a map at all (not the format, over the limits, too deep) throws `MindMapImportException`: nothing is imported in part. A text longer than the limit moves to the notes instead of being cut.
3. **PDF without a PDF library.** `pdf` (Apache-2.0) would bring `barcode`, `bidi` and `path_parsing`, which LifeFlow does not ship. A raster in a minimal PDF (`pdfWithImage`, 60 lines, Flate via `dart:io` zlib) needs no dependency and prints any script exactly as on screen, Vietnamese included. Trade-off: text in the PDF is not selectable; SVG is the vector export. Revisit if selectable PDF text is required (then add `pdf` with an inventory review).

## Consequences
- `mindmap_flutter`'s PDF export uses `dart:io`, so it is not available on the web (not a target).
- Round trips are tested for OPML and Markdown with text that looks like markup; FreeMind with a sample covering every element.
