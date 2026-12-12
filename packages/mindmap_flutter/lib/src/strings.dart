/// Every text the editor shows. English by default; a host passes its own
/// translations (LifeFlow maps them from its ARB files), so no text is
/// hard-coded in the widgets.
class MindMapStrings {
  const MindMapStrings({
    this.undo = 'Undo',
    this.redo = 'Redo',
    this.addChild = 'Add child',
    this.addSibling = 'Add sibling',
    this.edit = 'Edit text',
    this.delete = 'Delete',
    this.deleteNodeOnly = 'Delete node, keep children',
    this.duplicate = 'Duplicate branch',
    this.promote = 'Move up a level',
    this.demote = 'Move down a level',
    this.moveUp = 'Move up',
    this.moveDown = 'Move down',
    this.collapse = 'Collapse',
    this.expand = 'Expand',
    this.expandAll = 'Expand all',
    this.collapseAll = 'Collapse all',
    this.focusBranch = 'Focus on branch',
    this.showWholeMap = 'Show whole map',
    this.fitToScreen = 'Fit to screen',
    this.centerRoot = 'Center root',
    this.centerSelected = 'Center selected',
    this.zoomIn = 'Zoom in',
    this.zoomOut = 'Zoom out',
    this.link = 'Link to another node',
    this.linkHint = 'Tap the node to link to',
    this.cancel = 'Cancel',
    this.done = 'Done',
    this.search = 'Search',
    this.searchHint = 'Search text and notes',
    this.noResults = 'No results',
    this.layout = 'Layout',
    this.theme = 'Theme',
    this.exportTitle = 'Export',
    this.importTitle = 'Import',
    this.properties = 'Properties',
    this.outline = 'Outline',
    this.text = 'Text',
    this.notes = 'Notes',
    this.tags = 'Tags',
    this.addTag = 'Add tag',
    this.references = 'Links to items',
    this.addReference = 'Link an item',
    this.relationships = 'Links between nodes',
    this.relationshipLabel = 'Label',
    this.removeRelationship = 'Remove link',
    this.reverseRelationship = 'Reverse direction',
    this.background = 'Fill',
    this.textColor = 'Text colour',
    this.shape = 'Shape',
    this.border = 'Border',
    this.icon = 'Icon',
    this.bold = 'Bold',
    this.italic = 'Italic',
    this.alignment = 'Alignment',
    this.clear = 'Clear',
    this.noSelection = 'Select a node to see its properties',
    this.more = 'More',
    this.hiddenNodes = 'hidden',
    this.missingReference = 'Not available',
    this.minimap = 'Mini-map',
    this.layoutNames = const {
      'leftToRight': 'Left to right',
      'rightToLeft': 'Right to left',
      'topToBottom': 'Top to bottom',
      'balanced': 'Both sides',
      'radial': 'Radial',
    },
    this.shapeNames = const {
      'roundedRectangle': 'Rounded',
      'rectangle': 'Rectangle',
      'ellipse': 'Ellipse',
      'pill': 'Pill',
      'underline': 'Underline',
      'none': 'No shape',
    },
    this.borderNames = const {'solid': 'Solid', 'dashed': 'Dashed', 'dotted': 'Dotted', 'none': 'None'},
    this.alignNames = const {'start': 'Start', 'center': 'Center', 'end': 'End'},
    this.rejections = const {},
  });

  final String undo, redo, addChild, addSibling, edit, delete, deleteNodeOnly, duplicate, promote, demote;
  final String moveUp, moveDown, collapse, expand, expandAll, collapseAll, focusBranch, showWholeMap;
  final String fitToScreen, centerRoot, centerSelected, zoomIn, zoomOut, link, linkHint, cancel, done;
  final String search, searchHint, noResults, layout, theme, exportTitle, importTitle, properties, outline;
  final String text, notes, tags, addTag, references, addReference, relationships, relationshipLabel;
  final String removeRelationship, reverseRelationship, background, textColor, shape, border, icon, bold, italic;
  final String alignment, clear, noSelection, more, hiddenNodes, missingReference, minimap;

  /// By `LayoutType.name`.
  final Map<String, String> layoutNames;

  /// By `NodeShape.name`.
  final Map<String, String> shapeNames;
  final Map<String, String> borderNames;
  final Map<String, String> alignNames;

  /// Messages for refused commands, by `EditRejected.code`; the engine's
  /// English message is shown for a code not here.
  final Map<String, String> rejections;
}
