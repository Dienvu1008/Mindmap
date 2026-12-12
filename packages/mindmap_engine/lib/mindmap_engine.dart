/// A pure-Dart mind map engine.
///
/// - Model: [MindMap], [MindMapNode], [MindMapRelationship], styles,
///   [ResourceReference], [LayoutConfiguration], [MindMapTheme].
/// - Rules: [validateMindMap] and [MindMapLimits].
/// - Changes: [MindMapCommands] make [Edit]s; [applyEdit] applies them;
///   [MindMapSession] keeps undo and redo.
/// - Storage: [MindMapCodec] (canonical, versioned JSON).
/// - Layout: [computeLayout] (left-to-right, right-to-left, top-to-bottom,
///   balanced, radial).
/// - Search and view: [searchMindMap], [MindMapViewState].
/// - Files: [OpmlFormat], [MarkdownOutlineFormat], [FreeMindFormat],
///   [SvgExporter].
/// - Assistants: [MindMapProposal] (parse, check, preview).
library;

export 'src/ai/proposal.dart';
export 'src/edit/branch.dart';
export 'src/edit/commands.dart';
export 'src/edit/diff.dart';
export 'src/edit/merge.dart';
export 'src/edit/edit.dart';
export 'src/edit/session.dart';
export 'src/format/canonical_json.dart';
export 'src/format/codec.dart';
export 'src/formats/freemind.dart';
export 'src/formats/markdown.dart';
export 'src/formats/opml.dart';
export 'src/formats/pdf_image.dart';
export 'src/formats/report.dart';
export 'src/formats/svg.dart';
export 'src/layout/geometry.dart';
export 'src/layout/layout.dart';
export 'src/model/ids.dart';
export 'src/model/layout_config.dart';
export 'src/model/mind_map.dart';
export 'src/model/node.dart';
export 'src/model/order_key.dart';
export 'src/model/reference.dart';
export 'src/model/relationship.dart';
export 'src/model/style.dart' hide enumByName, onlyKeys, colorOf;
export 'src/model/theme.dart';
export 'src/model/validation.dart';
export 'src/render/resolved_style.dart';
export 'src/view/search.dart';
export 'src/view/view_state.dart';
