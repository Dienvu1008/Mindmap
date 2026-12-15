import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mindmap_engine/mindmap_engine.dart';

import 'context_menu.dart';
import 'controller.dart';
import 'painter.dart';
import 'strings.dart';
import 'text_sizer.dart';
import 'view_theme.dart';

enum _Mode { idle, pendingNode, pendingCanvas, panning, dragging, pinching, done }

/// The interactive map: pan and zoom, selection, inline editing, drag and
/// drop, linking, keyboard and context menus.
///
/// Mouse: drag a node to move it, drag the canvas to pan, wheel to zoom,
/// double-click to edit, right-click for the menu, Ctrl/Shift-click to
/// select several. Touch: drag to pan, pinch to zoom, tap to select,
/// double-tap to edit, long-press for the menu (or long-press and drag to
/// move a node), so editing never moves the canvas by accident.
class MindMapCanvas extends StatefulWidget {
  const MindMapCanvas({
    super.key,
    required this.controller,
    this.viewTheme,
    this.strings = const MindMapStrings(),
    this.onContextMenu,
    this.onOpenReference,
    this.autofocus = true,
  });

  final MindMapController controller;
  final MindMapViewTheme? viewTheme;
  final MindMapStrings strings;

  /// Replaces the built-in menu (right-click, long-press). [nodeId] is
  /// null on the empty canvas.
  final void Function(BuildContext context, Offset globalPosition, String? nodeId)? onContextMenu;

  /// Opening a node's link to an item of the host (from the menu).
  final void Function(ResourceReference ref)? onOpenReference;
  final bool autofocus;

  @override
  State<MindMapCanvas> createState() => MindMapCanvasState();
}

class MindMapCanvasState extends State<MindMapCanvas> {
  final _focus = FocusNode(debugLabel: 'MindMapCanvas');
  final _editFocus = FocusNode(debugLabel: 'MindMapCanvas.editor');
  final _edit = TextEditingController();
  String? _editingShown;

  final _pointers = <int, Offset>{};
  _Mode _mode = _Mode.idle;
  int? _primary;
  Offset _downAt = Offset.zero;
  String? _downNode;
  PointerDeviceKind _kind = PointerDeviceKind.mouse;
  bool _armed = false;
  Timer? _longPress;
  DateTime _lastTapAt = DateTime(0);
  String? _lastTapNode;
  double _pinchDistance = 1, _pinchZoom = 1, _panZoomScale = 1;
  Point2 _pinchFocalMap = Point2.zero;
  CanvasOverlay _overlay = CanvasOverlay.none;
  bool _centered = false;

  MindMapController get c => widget.controller;
  MindMapViewTheme get _theme => widget.viewTheme ?? MindMapViewTheme.of(context);

  bool _editorHadFocus = false;

  @override
  void initState() {
    super.initState();
    c.viewAndContent.addListener(_changed);
    // Leaving the inline editor (a toolbar's Done, another field, the back
    // key closing the keyboard) stores what was typed.
    _editFocus.addListener(() {
      if (_editFocus.hasFocus) {
        _editorHadFocus = true;
      } else if (_editorHadFocus) {
        _editorHadFocus = false;
        _commitEdit();
      }
    });
  }

  @override
  void didUpdateWidget(MindMapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.controller != widget.controller) {
      old.controller.viewAndContent.removeListener(_changed);
      widget.controller.viewAndContent.addListener(_changed);
      _centered = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = _theme;
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    final s = c.sizer;
    if (s.baseStyle != t.textStyle || s.maxTextWidth != t.maxNodeTextWidth || s.textScaler != scaler || s.textDirection != dir) {
      c.sizer = FlutterNodeSizer(map: c.map, baseStyle: t.textStyle, maxTextWidth: t.maxNodeTextWidth, textScaler: scaler, textDirection: dir);
      // Other widgets showing this controller (mini-map, outline) built
      // with the old sizes: tell them after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) c.refresh();
      });
    }
  }

  @override
  void dispose() {
    c.viewAndContent.removeListener(_changed);
    _longPress?.cancel();
    _focus.dispose();
    _editFocus.dispose();
    _edit.dispose();
    super.dispose();
  }

  void _changed() {
    final editing = c.view.editingId;
    if (editing != _editingShown) {
      _editingShown = editing;
      if (editing != null) {
        _edit.text = c.map.node(editing)?.text ?? '';
        _edit.selection = TextSelection(baseOffset: 0, extentOffset: _edit.text.length);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && c.view.editingId == editing) {
            c.ensureVisible(editing);
            _editFocus.requestFocus();
          }
        });
      } else if (_editFocus.hasFocus) {
        _focus.requestFocus();
      }
    }
    final r = c.lastRejection;
    if (r != null && mounted) {
      c.lastRejection = null;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text(widget.strings.rejections[r.code] ?? r.message), duration: const Duration(seconds: 2)));
    }
    if (mounted) setState(() {});
  }

  // ---- editing ------------------------------------------------------------

  void _commitEdit() {
    _editorHadFocus = false;
    if (c.view.editingId != null) c.endEdit(text: _edit.text);
  }

  void _cancelEdit() {
    _editorHadFocus = false;
    c.endEdit();
  }

  /// Starts editing the selected node with [text] typed over its text.
  void _typeToEdit(String text) {
    final id = c.primaryId;
    if (id == null || c.readOnly) return;
    c.beginEdit(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _edit.text = text;
      _edit.selection = TextSelection.collapsed(offset: text.length);
    });
  }

  // ---- pointers -----------------------------------------------------------

  NodeBox? _hit(Offset local) {
    final slop = _kind == PointerDeviceKind.touch ? 8 / c.view.zoom : 0.0;
    return c.layout.hitTest(c.toMap(local), slop: slop);
  }

  /// The collapsed-count badge of a node under [local], if any.
  String? _badgeHit(Offset local) {
    final p = c.toMap(local);
    for (final b in c.layout.boxes.values) {
      if (b.hiddenDescendants == 0) continue;
      final r = b.rect;
      final center = switch (b.direction) {
        BranchDirection.left => Point2(r.left - 11, r.center.y),
        BranchDirection.down => Point2(r.center.x, r.bottom + 11),
        _ => Point2(r.right + 11, r.center.y),
      };
      if (center.distanceTo(p) <= 12) return b.id;
    }
    return null;
  }

  double get _slop => _kind == PointerDeviceKind.touch ? kTouchSlop : 4;

  /// Set by the inline editor's own listener, which sees a pointer before
  /// the canvas does: a press inside the editor (to place the caret, to
  /// select a word) belongs to the text field, not to the canvas.
  bool _pointerInEditor = false;

  void _onDown(PointerDownEvent e) {
    if (_pointerInEditor) {
      _pointerInEditor = false;
      _mode = _Mode.done;
      return;
    }
    if (c.view.editingId != null) _commitEdit();
    if (!_focus.hasFocus) _focus.requestFocus();
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      _longPress?.cancel();
      _overlay = CanvasOverlay.none;
      _mode = _Mode.pinching;
      final ps = _pointers.values.toList();
      _pinchDistance = math.max((ps[0] - ps[1]).distance, 1);
      _pinchZoom = c.view.zoom;
      _pinchFocalMap = c.toMap((ps[0] + ps[1]) / 2);
      setState(() {});
      return;
    }
    if (_pointers.length > 2) return;
    _primary = e.pointer;
    _kind = e.kind;
    _downAt = e.localPosition;
    _armed = false;
    final hit = _hit(e.localPosition);
    _downNode = hit?.id;
    if (e.kind == PointerDeviceKind.mouse && e.buttons & kSecondaryMouseButton != 0) {
      _mode = _Mode.done;
      if (hit != null && !c.view.selected.contains(hit.id)) c.select(hit.id);
      _menu(e.position, hit?.id);
      return;
    }
    _mode = hit != null ? _Mode.pendingNode : _Mode.pendingCanvas;
    if (e.kind != PointerDeviceKind.mouse && hit != null) {
      _longPress = Timer(kLongPressTimeout, () {
        if (_mode != _Mode.pendingNode) return;
        _armed = true;
        HapticFeedback.selectionClick();
        if (!c.view.selected.contains(_downNode)) c.select(_downNode);
      });
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_mode == _Mode.pinching) {
      if (_pointers.length < 2) return;
      final ps = _pointers.values.toList();
      final focal = (ps[0] + ps[1]) / 2;
      final z = (_pinchZoom * (ps[0] - ps[1]).distance / _pinchDistance).clamp(MindMapViewState.minZoom, MindMapViewState.maxZoom);
      c.setViewport(zoom: z, panX: focal.dx - _pinchFocalMap.x * z, panY: focal.dy - _pinchFocalMap.y * z);
      return;
    }
    if (e.pointer != _primary) return;
    final moved = (e.localPosition - _downAt).distance > _slop;
    switch (_mode) {
      case _Mode.pendingNode:
        if (!moved) return;
        _longPress?.cancel();
        final canDrag = !c.readOnly && _downNode != c.map.rootId && (_kind == PointerDeviceKind.mouse || _armed);
        if (canDrag) {
          final ids = c.view.selected.contains(_downNode) ? c.selectedIds : [_downNode!];
          if (!c.view.selected.contains(_downNode)) c.select(_downNode);
          _mode = _Mode.dragging;
          _overlay = CanvasOverlay(dragIds: ids, dragAt: c.toMap(e.localPosition));
          setState(() {});
        } else {
          _mode = _Mode.panning;
          c.panBy(e.localPosition - _downAt);
        }
      case _Mode.pendingCanvas:
        if (!moved) return;
        _mode = _Mode.panning;
        c.panBy(e.localPosition - _downAt);
      case _Mode.panning:
        c.panBy(e.localDelta);
      case _Mode.dragging:
        final p = c.toMap(e.localPosition);
        setState(() => _overlay = CanvasOverlay(dragIds: _overlay.dragIds, dragAt: p, drop: _dropAt(p, _overlay.dragIds)));
      case _Mode.idle || _Mode.pinching || _Mode.done:
        break;
    }
  }

  void _onHover(PointerHoverEvent e) {
    if (c.linkingFrom != null) setState(() => _overlay = CanvasOverlay(linkFrom: c.linkingFrom, linkTo: c.toMap(e.localPosition)));
  }

  void _onUp(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    _longPress?.cancel();
    if (_mode == _Mode.pinching) {
      _mode = _pointers.isEmpty ? _Mode.idle : _Mode.done;
      return;
    }
    if (e.pointer != _primary) return;
    switch (_mode) {
      case _Mode.pendingNode:
        if (_armed) {
          _menu(e.position, _downNode);
        } else {
          _tapNode(_downNode!);
        }
      case _Mode.pendingCanvas:
        final badge = _badgeHit(e.localPosition);
        if (badge != null) {
          c.toggleCollapsed(badge);
        } else if (c.linkingFrom != null) {
          c.cancelLinking();
          _overlay = CanvasOverlay.none;
        } else {
          c.select(null);
        }
      case _Mode.dragging:
        final drop = _overlay.drop;
        final ids = _overlay.dragIds;
        setState(() => _overlay = CanvasOverlay.none);
        if (drop != null) _drop(ids, drop);
      case _Mode.idle || _Mode.panning || _Mode.pinching || _Mode.done:
        break;
    }
    _mode = _pointers.isEmpty ? _Mode.idle : _Mode.done;
  }

  void _onCancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    _longPress?.cancel();
    if (_mode == _Mode.dragging) setState(() => _overlay = CanvasOverlay.none);
    _mode = _pointers.isEmpty ? _Mode.idle : _Mode.done;
  }

  void _tapNode(String id) {
    if (c.linkingFrom != null) {
      c.completeLinking(id);
      _overlay = CanvasOverlay.none;
      return;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isShiftPressed || keys.isMetaPressed) {
      c.select(id, additive: true);
      return;
    }
    final now = DateTime.now();
    final isDouble = _lastTapNode == id && now.difference(_lastTapAt) < kDoubleTapTimeout;
    _lastTapAt = now;
    _lastTapNode = id;
    if (isDouble) {
      _lastTapNode = null;
      c.beginEdit(id);
    } else {
      c.select(id);
    }
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
        final s = ev as PointerScrollEvent;
        if (HardwareKeyboard.instance.isShiftPressed) {
          c.panBy(Offset(-s.scrollDelta.dy, -s.scrollDelta.dx));
        } else {
          c.zoomAt(s.localPosition, math.exp(-s.scrollDelta.dy / 400));
        }
      });
    }
  }

  void _onPanZoomStart(PointerPanZoomStartEvent e) => _panZoomScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    c.panBy(e.localPanDelta);
    final f = e.scale / _panZoomScale;
    _panZoomScale = e.scale;
    if (f != 1) c.zoomAt(e.localPosition, f);
  }

  // ---- drag and drop ------------------------------------------------------

  DropTarget? _dropAt(Point2 p, List<String> dragging) {
    final moving = {for (final id in dragging) ...c.map.subtreeIds(id)};
    NodeBox? target;
    for (final b in c.layout.boxes.values) {
      if (!moving.contains(b.id) && b.rect.inflate(6).contains(p) && (target == null || b.depth > target.depth)) target = b;
    }
    if (target == null) return null;
    if (target.id == c.layout.rootId || c.map.node(target.id)!.isRoot) return DropTarget(target.id, DropPlace.inside);
    final r = target.rect;
    final crossFraction = target.direction == BranchDirection.down ? (p.x - r.left) / r.width : (p.y - r.top) / r.height;
    final place = crossFraction < 0.25 ? DropPlace.before : (crossFraction > 0.75 ? DropPlace.after : DropPlace.inside);
    return DropTarget(target.id, place);
  }

  void _drop(List<String> ids, DropTarget t) {
    if (t.place == DropPlace.inside) {
      c.moveTo(ids, t.nodeId, null);
      return;
    }
    final target = c.map.node(t.nodeId)!;
    final parent = target.parentId!;
    final rest = [for (final s in c.map.childrenOf(parent)) if (!ids.contains(s.id)) s.id];
    final i = rest.indexOf(t.nodeId);
    c.moveTo(ids, parent, t.place == DropPlace.before ? i : i + 1);
  }

  // ---- menus and keys ------------------------------------------------------

  void _menu(Offset global, String? nodeId) {
    if (widget.onContextMenu != null) {
      widget.onContextMenu!(context, global, nodeId);
    } else {
      showMindMapContextMenu(context, controller: c, position: global, nodeId: nodeId, strings: widget.strings, onOpenReference: widget.onOpenReference);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (c.view.editingId != null) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final ctrl = keys.isControlPressed || keys.isMetaPressed;
    final shift = keys.isShiftPressed;
    final k = e.logicalKey;
    bool done(void Function() f) {
      f();
      return true;
    }

    final handled = switch (k) {
      LogicalKeyboardKey.keyZ when ctrl => done(shift ? c.redo : c.undo),
      LogicalKeyboardKey.keyY when ctrl => done(c.redo),
      LogicalKeyboardKey.keyD when ctrl => done(c.duplicateSelected),
      LogicalKeyboardKey.keyA when ctrl => done(c.selectAll),
      LogicalKeyboardKey.keyL when ctrl => done(c.startLinking),
      LogicalKeyboardKey.digit0 when ctrl => done(c.fitToScreen),
      LogicalKeyboardKey.equal || LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd when ctrl => done(() => c.zoomBy(1.2)),
      LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract when ctrl => done(() => c.zoomBy(1 / 1.2)),
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter => done(() => c.addSibling(before: shift)),
      LogicalKeyboardKey.tab => done(shift ? c.promoteSelected : c.addChild),
      LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace => done(() => c.deleteSelected(mode: shift ? DeleteMode.keepChildren : DeleteMode.subtree)),
      LogicalKeyboardKey.f2 => done(() {
          if (c.primaryId != null) c.beginEdit(c.primaryId!);
        }),
      LogicalKeyboardKey.escape => done(() {
          if (c.linkingFrom != null) {
            c.cancelLinking();
            _overlay = CanvasOverlay.none;
          } else if (c.view.selected.isNotEmpty) {
            c.select(null);
          } else {
            c.focusBranch(null);
          }
        }),
      LogicalKeyboardKey.space => done(() {
          if (c.primaryId != null) c.toggleCollapsed(c.primaryId!);
        }),
      LogicalKeyboardKey.arrowUp when keys.isAltPressed => done(() => c.moveSelected(-1)),
      LogicalKeyboardKey.arrowDown when keys.isAltPressed => done(() => c.moveSelected(1)),
      LogicalKeyboardKey.arrowLeft => done(() => c.navigate(NavDirection.left)),
      LogicalKeyboardKey.arrowRight => done(() => c.navigate(NavDirection.right)),
      LogicalKeyboardKey.arrowUp => done(() => c.navigate(NavDirection.up)),
      LogicalKeyboardKey.arrowDown => done(() => c.navigate(NavDirection.down)),
      LogicalKeyboardKey.home => done(() => c.centerOn()),
      LogicalKeyboardKey.period => done(() => c.centerOn(c.primaryId)),
      _ => false,
    };
    if (handled) return KeyEventResult.handled;
    final ch = e.character;
    if (!ctrl && !keys.isAltPressed && ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20 && ch.codeUnitAt(0) != 0x7f && c.primaryId != null) {
      _typeToEdit(ch);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onEditorKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter when !shift:
        _commitEdit();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        _cancelEdit();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.tab:
        _commitEdit();
        shift ? c.promoteSelected() : c.addChild();
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = _theme;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      if (c.viewportSize != size) {
        c.viewportSize = size;
        if (!_centered && size.width > 0 && size.height > 0) {
          _centered = true;
          final v = c.view;
          if (v.panX == 0 && v.panY == 0) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? c.showStart() : null);
        }
      }
      final layout = c.layout;
      final view = c.view;
      final linkOverlay = c.linkingFrom == null
          ? (_overlay.linkFrom != null ? CanvasOverlay.none : _overlay)
          : (_overlay.linkFrom == null ? CanvasOverlay(linkFrom: c.linkingFrom) : _overlay);
      return Focus(
        focusNode: _focus,
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: _mode == _Mode.dragging
              ? SystemMouseCursors.grabbing
              : (c.linkingFrom != null ? SystemMouseCursors.precise : SystemMouseCursors.basic),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            onPointerHover: _onHover,
            onPointerSignal: _onSignal,
            onPointerPanZoomStart: _onPanZoomStart,
            onPointerPanZoomUpdate: _onPanZoomUpdate,
            child: Stack(children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: MindMapPainter(
                      map: c.map,
                      layout: layout,
                      sizer: c.sizer,
                      zoom: view.zoom,
                      pan: Offset(view.panX, view.panY),
                      viewTheme: theme,
                      selected: view.selected,
                      highlighted: c.highlighted,
                      editingId: view.editingId,
                      overlay: linkOverlay,
                    ),
                  ),
                ),
              ),
              ..._semantics(layout, view),
              if (view.editingId != null && layout.boxes[view.editingId] != null) _editor(layout.boxes[view.editingId]!, theme),
            ]),
          ),
        ),
      );
    });
  }

  /// Invisible nodes for screen readers, for what is on screen.
  List<Widget> _semantics(MindMapLayout layout, MindMapViewState view) {
    final out = <Widget>[];
    for (final b in layout.boxesIn(c.visibleRect)) {
      if (out.length >= 200) break;
      final n = c.map.node(b.id);
      if (n == null || b.id == view.editingId) continue;
      final tl = c.toScreen(Point2(b.rect.left, b.rect.top));
      out.add(Positioned(
        left: tl.dx,
        top: tl.dy,
        width: b.rect.width * view.zoom,
        height: b.rect.height * view.zoom,
        child: IgnorePointer(
          child: Semantics(
            key: ValueKey('mindmap-node-${b.id}'),
            label: n.text.isEmpty ? ' ' : n.text,
            hint: b.hiddenDescendants > 0 ? '${b.hiddenDescendants} ${widget.strings.hiddenNodes}' : null,
            selected: view.selected.contains(b.id),
            button: true,
            onTap: () => c.select(b.id),
            onLongPress: () => c.beginEdit(b.id),
            child: const SizedBox.expand(),
          ),
        ),
      ));
    }
    return out;
  }

  Widget _editor(NodeBox box, MindMapViewTheme theme) {
    final depth = c.map.depthOf(box.id) ?? 0;
    final st = resolveNodeStyle(c.map, box.id, depth: depth, branchIndex: box.branchIndex);
    final z = c.view.zoom;
    final tl = c.toScreen(Point2(box.rect.left, box.rect.top));
    final style = c.sizer.styleFor(st).copyWith(fontSize: (c.sizer.baseStyle.fontSize ?? 14) * st.fontScale * z);
    final pad = c.sizer.padding * z;
    final bg = Color(st.background.value);
    return Positioned(
      left: tl.dx,
      top: tl.dy,
      child: Listener(
        onPointerDown: (_) => _pointerInEditor = true,
        child: Focus(
        onKeyEvent: _onEditorKey,
        child: Material(
          elevation: 4,
          color: bg.a == 0 ? Color(c.map.theme.background.value) : bg,
          borderRadius: BorderRadius.circular(8 * z),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: math.max(box.rect.width * z, 80),
              maxWidth: math.max(box.rect.width * z, (theme.maxNodeTextWidth + 40) * z),
              minHeight: box.rect.height * z,
            ),
            child: IntrinsicWidth(
              child: TextField(
                key: const ValueKey('mindmap-inline-editor'),
                controller: _edit,
                focusNode: _editFocus,
                style: style,
                textAlign: FlutterNodeSizer.alignOf(st.align),
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: pad),
                onTapOutside: (_) => _commitEdit(),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
