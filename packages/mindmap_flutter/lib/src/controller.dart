import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'text_sizer.dart';

/// Arrow-key navigation, in screen terms.
enum NavDirection { left, right, up, down }

/// The editor's state: the map (through a [MindMapSession], so every change
/// is an undoable [Edit]), the view (selection, folding, zoom, position),
/// and the layout of what is shown.
///
/// The controller never stores anything. A host listens with
/// [addEditListener] and persists the map its own way (LifeFlow through its
/// command gateway, a standalone app to a file). Changes from elsewhere
/// come in with [replaceMap].
class MindMapController extends ChangeNotifier {
  MindMapController({
    required MindMap map,
    IdGenerator? ids,
    this.limits = MindMapLimits.standard,
    MindMapViewState? view,
    bool readOnly = false,
    EditHistory? history,
    DateTime Function()? clock,
    int autoCollapseAbove = 200,
  })  : _readOnly = readOnly,
        commands = MindMapCommands(ids: ids, limits: limits),
        session = MindMapSession(map, history: history, limits: limits, clock: clock),
        _view = (view ?? _firstView(map, autoCollapseAbove)).prunedTo(map) {
    session.addListener(_onSession);
  }

  /// The view of a map opened for the first time (no saved view): a map
  /// larger than [autoCollapseAbove] nodes opens with its first-level
  /// branches folded, so the root and its topics are what one sees, not
  /// lines leading off screen. Branches open with a tap on their count.
  static MindMapViewState _firstView(MindMap map, int autoCollapseAbove) {
    if (map.nodeCount <= autoCollapseAbove) return MindMapViewState();
    return MindMapViewState(collapsed: {
      for (final c in map.childrenOf(map.rootId))
        if (map.hasChildren(c.id)) c.id,
    });
  }

  final MindMapLimits limits;
  final MindMapCommands commands;
  final MindMapSession session;

  MindMap get map => session.map;
  EditHistory get history => session.history;

  bool _readOnly;
  bool get readOnly => _readOnly;
  set readOnly(bool v) {
    if (v == _readOnly) return;
    _readOnly = v;
    if (v) _view = _view.copyWith(clearEditing: true);
    notifyListeners();
  }

  MindMapViewState _view;
  MindMapViewState get view => _view;

  /// The last refused command (shown by the editor, then cleared).
  EditRejected? lastRejection;

  final _editListeners = <void Function(SessionChange)>[];

  /// Called after every change of the map: an edit, an undo, a redo (not
  /// for [replaceMap]). The host saves here.
  void addEditListener(void Function(SessionChange change) l) => _editListeners.add(l);
  void removeEditListener(void Function(SessionChange change) l) => _editListeners.remove(l);

  void _onSession(SessionChange c) {
    // Layouts place the root differently (its left edge at the origin for
    // left-to-right, its centre for radial): bring it back to the middle.
    final layoutTypeChanged = c.before.layout.type != c.after.layout.type;
    _layout = null;
    _sizer?.forMap(c.after);
    final focus = c.edit.focus.where(c.after.contains).toList();
    _view = _view.prunedTo(c.after).copyWith(
          selected: focus.isNotEmpty ? focus.toSet() : null,
          collapsed: {
            ..._view.collapsed.where(c.after.contains),
          }.difference({for (final f in focus) ...c.after.ancestorsOf(f).map((a) => a.id)}),
        );
    if (c.kind != SessionChangeKind.replace) {
      for (final l in List.of(_editListeners)) {
        l(c);
      }
    }
    notifyListeners();
    if (layoutTypeChanged) showStart();
  }

  // ---- layout -------------------------------------------------------------

  FlutterNodeSizer? _sizer;
  MindMapLayout? _layout;

  /// The text measurer; the canvas sets it from its text style and scaler.
  /// Setting it does not notify (it happens while the canvas builds); the
  /// canvas notifies after the frame.
  FlutterNodeSizer get sizer => _sizer ??= FlutterNodeSizer(map: map);
  set sizer(FlutterNodeSizer s) {
    _sizer = s..forMap(map);
    _layout = null;
  }

  /// Tells listeners that what is shown changed without an edit (a new
  /// text measurer, a new viewport).
  void refresh() => notifyListeners();

  /// What is shown, laid out (cached until the map or the view changes).
  MindMapLayout get layout => _layout ??= computeLayout(map, collapsed: _view.collapsed, sizer: sizer, focusId: _view.focusId);

  // ---- running commands ---------------------------------------------------

  /// Builds an edit with [build] and applies it. A refused command sets
  /// [lastRejection] and returns false; nothing changes.
  bool run(Edit Function(MindMap map, MindMapCommands commands) build) {
    if (_readOnly) return false;
    try {
      final e = build(map, commands);
      if (e.isEmpty) return false;
      session.apply(e);
      lastRejection = null;
      return true;
    } on EditRejected catch (r) {
      lastRejection = r;
      notifyListeners();
      return false;
    } on InvalidMindMapException catch (x) {
      lastRejection = EditRejected(x.issues.first.code, x.issues.first.message);
      notifyListeners();
      return false;
    }
  }

  void undo() {
    if (!_readOnly && history.canUndo) session.undo();
  }

  void redo() {
    if (!_readOnly && history.canRedo) session.redo();
  }

  /// Another value of the map (a revision restored, a newer copy from sync).
  /// The history is cleared: its edits were made against the old value.
  void replaceMap(MindMap next) {
    session.replace(next);
  }

  String? get primaryId => _view.selected.isEmpty ? null : _view.selected.first;
  List<String> get selectedIds => MindMapCommands.topmost(map, _view.selected);

  /// Adds a child of the selected node (the root when none) and starts
  /// editing it.
  void addChild({String text = ''}) {
    final p = primaryId ?? map.rootId;
    if (run((m, c) => c.addChild(m, p, text: text))) beginEdit(primaryId!);
  }

  void addSibling({String text = '', bool before = false}) {
    final p = primaryId;
    if (p == null || p == map.rootId) {
      addChild(text: text);
      return;
    }
    if (run((m, c) => c.addSibling(m, p, text: text, before: before))) beginEdit(primaryId!);
  }

  void deleteSelected({DeleteMode mode = DeleteMode.subtree}) {
    final ids = _view.selected.where((id) => id != map.rootId).toList();
    if (ids.isEmpty) return;
    run((m, c) => c.delete(m, ids, mode: mode));
  }

  void duplicateSelected() {
    final ids = selectedIds.where((id) => id != map.rootId).toList();
    if (ids.isNotEmpty) run((m, c) => c.duplicate(m, ids));
  }

  void promoteSelected() {
    final p = primaryId;
    if (p != null) run((m, c) => c.promote(m, p));
  }

  void demoteSelected() {
    final p = primaryId;
    if (p != null) run((m, c) => c.demote(m, p));
  }

  void moveSelected(int delta) {
    final p = primaryId;
    if (p != null) run((m, c) => c.reorder(m, p, delta));
  }

  void setText(String id, String text) {
    if (map.node(id)?.text == text) return;
    run((m, c) => c.setText(m, id, text));
  }

  /// Drops [ids] under [parentId] at [index].
  bool moveTo(List<String> ids, String parentId, int? index) => run((m, c) => c.move(m, ids, parentId: parentId, index: index));

  // ---- selection and editing ---------------------------------------------

  void _setView(MindMapViewState v) {
    final layoutChanged = v.collapsed != _view.collapsed || v.focusId != _view.focusId;
    _view = v;
    if (layoutChanged) _layout = null;
    notifyListeners();
  }

  final _viewport = _Notifier();

  /// Tells only when the zoom or the position changed. Panning notifies
  /// this, not the controller itself, so toolbars, panels and the outline
  /// do not rebuild on every frame of a pan; the canvas and the mini-map
  /// listen to both.
  Listenable get viewportListenable => _viewport;

  /// The controller and its viewport, for widgets that draw the view.
  late final Listenable viewAndContent = Listenable.merge([this, _viewport]);

  void select(String? id, {bool additive = false}) {
    if (id == null) {
      if (_view.selected.isNotEmpty) _setView(_view.copyWith(selected: const {}));
      return;
    }
    if (!map.contains(id)) return;
    final next = additive
        ? (_view.selected.contains(id) ? ({..._view.selected}..remove(id)) : {..._view.selected, id})
        : {id};
    _setView(_view.copyWith(selected: next));
  }

  void selectAll() => _setView(_view.copyWith(selected: layout.boxes.keys.toSet()));

  void beginEdit(String id) {
    if (_readOnly || !map.contains(id)) return;
    _setView(_view.copyWith(editingId: id, selected: {id}));
    // A new child or sibling can land off screen (on a phone, often):
    // the view follows the node being typed into.
    ensureVisible(id);
  }

  /// Ends inline editing; with [text], stores it (one undoable edit).
  void endEdit({String? text}) {
    final id = _view.editingId;
    if (id == null) return;
    _setView(_view.copyWith(clearEditing: true));
    if (text != null) setText(id, text);
  }

  // ---- linking two nodes ---------------------------------------------------

  String? _linkingFrom;

  /// The node a new relationship starts from, while the person picks its
  /// other end.
  String? get linkingFrom => _linkingFrom;

  void startLinking([String? fromId]) {
    final id = fromId ?? primaryId;
    if (_readOnly || id == null || !map.contains(id)) return;
    _linkingFrom = id;
    notifyListeners();
  }

  void cancelLinking() {
    if (_linkingFrom == null) return;
    _linkingFrom = null;
    notifyListeners();
  }

  /// Ends linking at [targetId] with a new relationship.
  bool completeLinking(String targetId) {
    final from = _linkingFrom;
    _linkingFrom = null;
    if (from == null || from == targetId) {
      notifyListeners();
      return false;
    }
    final ok = run((m, c) => c.addRelationship(m, from, targetId));
    if (!ok) notifyListeners();
    return ok;
  }

  // ---- folding and focus ---------------------------------------------------

  void toggleCollapsed(String id) => setCollapsed(id, !_view.collapsed.contains(id));

  void setCollapsed(String id, bool collapsed) {
    if (!map.hasChildren(id)) return;
    final next = {..._view.collapsed};
    collapsed ? next.add(id) : next.remove(id);
    // A collapsed branch hides its selected descendants: select it instead.
    var selected = _view.selected;
    if (collapsed && selected.any((s) => s != id && map.isSelfOrAncestor(id, s))) {
      selected = {...selected.where((s) => !map.isSelfOrAncestor(id, s)), id};
    }
    _setView(_view.copyWith(collapsed: next, selected: selected));
  }

  void expandAll() => _setView(_view.copyWith(collapsed: const {}));

  /// Collapses every node at [depth] (1: the first-level branches).
  void collapseToDepth(int depth) {
    final ids = {for (final n in map.nodes.values) if (map.depthOf(n.id) == depth && map.hasChildren(n.id)) n.id};
    _setView(_view.copyWith(collapsed: ids, selected: {for (final s in _view.selected) if ((map.depthOf(s) ?? 0) <= depth) s}));
  }

  /// Shows only the branch at [id] (null: the whole map again).
  void focusBranch(String? id) => _setView(id == null || id == map.rootId ? _view.copyWith(clearFocus: true) : _view.copyWith(focusId: id));

  /// Makes [id] shown: expands its ancestors (and leaves a focus that does
  /// not hold it).
  void reveal(String id) {
    final up = ancestorsToExpand(map, id, _view.collapsed);
    var v = _view;
    if (up.isNotEmpty) v = v.copyWith(collapsed: _view.collapsed.difference(up));
    if (v.focusId != null && !map.isSelfOrAncestor(v.focusId!, id)) v = v.copyWith(clearFocus: true);
    if (!identical(v, _view)) _setView(v);
  }

  // ---- viewport -----------------------------------------------------------

  Size viewportSize = Size.zero;

  /// Screen position of a map point.
  Offset toScreen(Point2 p) => Offset(p.x * _view.zoom + _view.panX, p.y * _view.zoom + _view.panY);

  /// Map position of a screen point.
  Point2 toMap(Offset o) => Point2((o.dx - _view.panX) / _view.zoom, (o.dy - _view.panY) / _view.zoom);

  /// The part of the map on screen.
  Rect2 get visibleRect {
    final a = toMap(Offset.zero), b = toMap(Offset(viewportSize.width, viewportSize.height));
    return Rect2.fromLTRB(a.x, a.y, b.x, b.y);
  }

  void setViewport({double? zoom, double? panX, double? panY}) {
    final next = _view.copyWith(zoom: zoom, panX: panX, panY: panY);
    if (next.zoom == _view.zoom && next.panX == _view.panX && next.panY == _view.panY) return;
    _view = next;
    _viewport.ping();
  }

  void panBy(Offset d) => setViewport(panX: _view.panX + d.dx, panY: _view.panY + d.dy);

  /// Zooms by [factor] keeping the map point under [focal] (screen) still.
  void zoomAt(Offset focal, double factor) {
    final z = (_view.zoom * factor).clamp(MindMapViewState.minZoom, MindMapViewState.maxZoom);
    final m = toMap(focal);
    setViewport(zoom: z, panX: focal.dx - m.x * z, panY: focal.dy - m.y * z);
  }

  void zoomBy(double factor) => zoomAt(Offset(viewportSize.width / 2, viewportSize.height / 2), factor);

  /// The whole shown map in view (with a margin), at most at 100 %.
  void fitToScreen({double margin = 32}) {
    if (viewportSize.isEmpty) return;
    final b = layout.bounds;
    final z = math.min(
      (viewportSize.width - 2 * margin) / math.max(b.width, 1),
      (viewportSize.height - 2 * margin) / math.max(b.height, 1),
    ).clamp(MindMapViewState.minZoom, 1.0);
    final c = b.center;
    setViewport(zoom: z, panX: viewportSize.width / 2 - c.x * z, panY: viewportSize.height / 2 - c.y * z);
  }

  /// The view a map opens with: everything shown, fitted, when that is
  /// still readable (at least [minReadableZoom], at most 100 %); otherwise
  /// the root in the middle at 100 %.
  void showStart({double minReadableZoom = 0.6, double margin = 24}) {
    if (viewportSize.isEmpty) return;
    final b = layout.bounds;
    final z = math.min(
      (viewportSize.width - 2 * margin) / math.max(b.width, 1),
      (viewportSize.height - 2 * margin) / math.max(b.height, 1),
    );
    if (z >= minReadableZoom) {
      fitToScreen(margin: margin);
    } else {
      setViewport(zoom: 1);
      centerOn();
    }
  }

  /// Moves the view so [id] (default: the root) is in the middle.
  void centerOn([String? id]) {
    final box = layout.boxes[id ?? layout.rootId];
    if (box == null || viewportSize.isEmpty) return;
    final c = box.rect.center;
    setViewport(panX: viewportSize.width / 2 - c.x * _view.zoom, panY: viewportSize.height / 2 - c.y * _view.zoom);
  }

  /// Moves the view only as far as needed for [id] to be on screen.
  void ensureVisible(String id, {double margin = 24}) {
    final box = layout.boxes[id];
    if (box == null || viewportSize.isEmpty) return;
    final tl = toScreen(Point2(box.rect.left, box.rect.top));
    final br = toScreen(Point2(box.rect.right, box.rect.bottom));
    var dx = 0.0, dy = 0.0;
    if (tl.dx < margin) dx = margin - tl.dx;
    if (br.dx > viewportSize.width - margin) dx = viewportSize.width - margin - br.dx;
    if (tl.dy < margin) dy = margin - tl.dy;
    if (br.dy > viewportSize.height - margin) dy = viewportSize.height - margin - br.dy;
    if (dx != 0 || dy != 0) panBy(Offset(dx, dy));
  }

  // ---- keyboard navigation ------------------------------------------------

  /// Selects the node next to the selected one in [dir], by where nodes
  /// are on screen: towards the children, the parent, or the siblings.
  void navigate(NavDirection dir) {
    final id = primaryId;
    if (id == null) {
      select(layout.rootId);
      return;
    }
    final box = layout.boxes[id];
    if (box == null) return;
    final growth = box.direction;
    final parent = map.node(id)!.parentId;
    final kids = [for (final c in map.childrenOf(id)) if (layout.boxes.containsKey(c.id)) c.id];

    // The direction that leads to the children, and back to the parent.
    NavDirection? toChildren = switch (growth) {
      BranchDirection.right => NavDirection.right,
      BranchDirection.left => NavDirection.left,
      BranchDirection.down => NavDirection.down,
      BranchDirection.outward => null,
    };
    if (id == layout.rootId && layout.type == LayoutType.balanced) toChildren = null;

    String? target;
    if (toChildren != null && dir == toChildren) {
      if (kids.isNotEmpty) target = kids[kids.length ~/ 2];
    } else if (toChildren != null && dir == _opposite(toChildren)) {
      if (id != layout.rootId && parent != null) target = parent;
    }
    target ??= _nearest(box.rect.center, dir, exclude: id);
    if (target != null) {
      select(target);
      ensureVisible(target);
    }
  }

  static NavDirection _opposite(NavDirection d) => switch (d) {
        NavDirection.left => NavDirection.right,
        NavDirection.right => NavDirection.left,
        NavDirection.up => NavDirection.down,
        NavDirection.down => NavDirection.up,
      };

  /// The closest shown node in [dir] from [from], favouring nodes in line.
  String? _nearest(Point2 from, NavDirection dir, {required String exclude}) {
    String? best;
    var bestScore = double.infinity;
    for (final b in layout.boxes.values) {
      if (b.id == exclude) continue;
      final c = b.rect.center;
      final dx = c.x - from.x, dy = c.y - from.y;
      final (along, across) = switch (dir) {
        NavDirection.right => (dx, dy),
        NavDirection.left => (-dx, dy),
        NavDirection.down => (dy, dx),
        NavDirection.up => (-dy, dx),
      };
      if (along <= 1) continue;
      final score = along + across.abs() * 2;
      if (score < bestScore) {
        bestScore = score;
        best = b.id;
      }
    }
    return best;
  }

  // ---- search -------------------------------------------------------------

  List<SearchHit> _hits = const [];
  int _hitIndex = -1;
  String _query = '';

  List<SearchHit> get searchHits => _hits;
  int get searchIndex => _hitIndex;
  String get searchQuery => _query;
  Set<String> get highlighted => {for (final h in _hits) h.nodeId};

  void search(String query, {SearchOptions options = const SearchOptions()}) {
    _query = query;
    final hits = searchMindMap(map, query, options: options);
    // One entry per node, in tree order.
    final seen = <String>{};
    _hits = [for (final h in hits) if (seen.add(h.nodeId)) h];
    _hitIndex = _hits.isEmpty ? -1 : 0;
    if (_hits.isNotEmpty) {
      _goTo(_hits.first.nodeId);
    } else {
      notifyListeners();
    }
  }

  void nextHit([int step = 1]) {
    if (_hits.isEmpty) return;
    _hitIndex = (_hitIndex + step) % _hits.length;
    if (_hitIndex < 0) _hitIndex += _hits.length;
    _goTo(_hits[_hitIndex].nodeId);
  }

  void clearSearch() {
    _hits = const [];
    _hitIndex = -1;
    _query = '';
    notifyListeners();
  }

  void _goTo(String id) {
    reveal(id);
    select(id);
    centerOn(id);
  }

  @override
  void dispose() {
    session.removeListener(_onSession);
    _viewport.dispose();
    super.dispose();
  }
}

class _Notifier extends ChangeNotifier {
  void ping() => notifyListeners();
}
