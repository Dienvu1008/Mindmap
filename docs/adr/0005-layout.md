# ADR-0005: Deterministic layouts in the engine, positions never stored

- Status: Accepted
- Date: 2026-12-12

## Decision
1. `computeLayout(map, collapsed, sizer, config, focusId)` lives in `mindmap_engine` and is a pure function of the tree (child order included), the folded branches, the configuration and the node sizes. The result (`MindMapLayout`: a box per shown node, connectors, bounds, a grid index for hit testing and culling) is never stored in the map.
2. **Tree layouts** (left-to-right, right-to-left, top-to-bottom, balanced): each subtree takes its own band across the growth direction; a parent sits in the middle of its children's band (or level with the first child, `ParentAlignment.start`); children start one gap past their parent's far side. Bands of different subtrees never overlap, so boxes cannot overlap and lines cannot cross boxes or each other. The balanced layout splits first-level branches between the two sides by band height, first ones to the right.
3. **Radial**: rings by level, wedges by leaf count. Ring radii are chosen so the circles around boxes keep a gap between neighbours on a ring (from the wedge angle) and between rings.
4. **Sizes** come from a `NodeSizer`: `FlutterNodeSizer` (Flutter text engine, cached paragraphs reused for painting) on screen; `EstimatedNodeSizer` headless.
5. Coordinates are relative to the root, so adding nodes does not move the root on screen.
6. Recomputed when the map, the folding, the focus or the sizer changes (the controller caches it per value).

## Verification
Property tests: no two boxes overlap, for every layout type, over random maps (bushy and narrow), a 200-level chain and a 5 000-node map; equal input gives equal output; growth directions; hit testing and culling after building the index. Timings in [../benchmarks.md](../benchmarks.md).
