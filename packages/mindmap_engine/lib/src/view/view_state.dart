import '../model/mind_map.dart';

/// What one device shows of a map: zoom, position, selection, folded
/// branches. Kept apart from the map's content: it is never part of the
/// canonical text, so changing it is not an edit and does not sync as
/// content. A host may store it per device ([toJson]).
final class MindMapViewState {
  MindMapViewState({
    this.zoom = 1,
    this.panX = 0,
    this.panY = 0,
    Set<String> selected = const {},
    Set<String> collapsed = const {},
    this.editingId,
    this.focusId,
    this.activePanel,
  })  : selected = Set.unmodifiable(selected),
        collapsed = Set.unmodifiable(collapsed);

  final double zoom;

  /// Screen offset of the map's origin (the root), in logical pixels.
  final double panX;
  final double panY;
  final Set<String> selected;
  final Set<String> collapsed;
  final String? editingId;

  /// A branch shown alone ("focus on branch"); null shows the whole map.
  final String? focusId;

  /// The host's name of the open side panel, if any.
  final String? activePanel;

  static const minZoom = 0.1;
  static const maxZoom = 4.0;

  MindMapViewState copyWith({
    double? zoom,
    double? panX,
    double? panY,
    Set<String>? selected,
    Set<String>? collapsed,
    String? editingId,
    bool clearEditing = false,
    String? focusId,
    bool clearFocus = false,
    String? activePanel,
    bool clearPanel = false,
  }) =>
      MindMapViewState(
        zoom: (zoom ?? this.zoom).clamp(minZoom, maxZoom),
        panX: panX ?? this.panX,
        panY: panY ?? this.panY,
        selected: selected ?? this.selected,
        collapsed: collapsed ?? this.collapsed,
        editingId: clearEditing ? null : editingId ?? this.editingId,
        focusId: clearFocus ? null : focusId ?? this.focusId,
        activePanel: clearPanel ? null : activePanel ?? this.activePanel,
      );

  /// This state with ids that are no longer in [map] dropped.
  MindMapViewState prunedTo(MindMap map) => MindMapViewState(
        zoom: zoom,
        panX: panX,
        panY: panY,
        selected: {for (final id in selected) if (map.contains(id)) id},
        collapsed: {for (final id in collapsed) if (map.contains(id) && map.hasChildren(id)) id},
        editingId: editingId != null && map.contains(editingId!) ? editingId : null,
        focusId: focusId != null && map.contains(focusId!) ? focusId : null,
        activePanel: activePanel,
      );

  Map<String, Object?> toJson() => {
        'zoom': zoom,
        'panX': panX,
        'panY': panY,
        if (collapsed.isNotEmpty) 'collapsed': collapsed.toList()..sort(),
        if (focusId != null) 'focus': focusId,
      };

  /// Reads what [toJson] wrote; a damaged value gives the default view
  /// (view state is never worth refusing to open a map).
  factory MindMapViewState.fromJson(Object? json) {
    if (json is! Map<String, Object?>) return MindMapViewState();
    double number(Object? v, double d) => v is num && v.isFinite ? v.toDouble() : d;
    final c = json['collapsed'];
    final f = json['focus'];
    return MindMapViewState(
      zoom: number(json['zoom'], 1).clamp(minZoom, maxZoom),
      panX: number(json['panX'], 0),
      panY: number(json['panY'], 0),
      collapsed: c is List ? {for (final x in c) if (x is String) x} : const {},
      focusId: f is String ? f : null,
    );
  }
}
