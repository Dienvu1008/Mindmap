/// A Flutter mind map editor on top of `mindmap_engine`.
///
/// - [MindMapController]: the map (undoable edits), view state, layout.
/// - [MindMapCanvas]: the interactive canvas alone.
/// - [MindMapEditor]: canvas, toolbars and panels, adaptive to the width.
/// - [MindMapMinimap], [MindMapOutline], [MindMapPropertiesPanel],
///   [MindMapSearchBar]: the parts, for hosts that compose their own UI.
/// - [MindMapExport]: PNG, SVG and PDF.
///
/// The engine's public API is re-exported.
library;

export 'package:mindmap_engine/mindmap_engine.dart';

export 'src/canvas.dart' show MindMapCanvas, MindMapCanvasState;
export 'src/context_menu.dart' show showMindMapContextMenu;
export 'src/controller.dart' show MindMapController, NavDirection;
export 'src/editor.dart' show MindMapEditor;
export 'src/export.dart' show MindMapExport;
export 'src/minimap.dart' show MindMapMinimap;
export 'src/painter.dart' show MindMapPainter, CanvasOverlay, DropTarget, DropPlace;
export 'src/proposal_dialog.dart' show showProposalPreview, ProposalStrings;
export 'src/panels.dart' show MindMapPropertiesPanel, MindMapOutline, MindMapSearchBar, ReferenceResolver;
export 'src/strings.dart' show MindMapStrings;
export 'src/text_sizer.dart' show FlutterNodeSizer;
export 'src/view_theme.dart' show MindMapViewTheme;
