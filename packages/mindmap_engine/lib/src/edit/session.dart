import '../model/mind_map.dart';
import '../model/validation.dart';
import 'edit.dart';

/// Undo and redo stacks of [Edit]s, with a size limit (the oldest edits
/// are dropped first).
final class EditHistory {
  EditHistory({this.limit = 200}) : assert(limit > 0);
  final int limit;
  final _undo = <Edit>[];
  final _redo = <Edit>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;
  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;
  int get undoDepth => _undo.length;
  int get redoDepth => _redo.length;

  /// A new edit: it can be undone, and nothing can be redone any more.
  void record(Edit edit) {
    if (edit.isEmpty) return;
    _undo.add(edit);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  Edit? popUndo() => _undo.isEmpty ? null : _undo.removeLast();
  Edit? popRedo() => _redo.isEmpty ? null : _redo.removeLast();
  void pushRedo(Edit e) => _redo.add(e);
  void pushUndo(Edit e) {
    _undo.add(e);
    if (_undo.length > limit) _undo.removeAt(0);
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}

/// What a session did, for listeners (a host saving the map, a view
/// selecting nodes).
final class SessionChange {
  const SessionChange({required this.before, required this.after, required this.edit, required this.kind});
  final MindMap before;
  final MindMap after;

  /// The edit as applied (for an undo, the inverse of the recorded edit).
  final Edit edit;
  final SessionChangeKind kind;
}

enum SessionChangeKind { apply, undo, redo, replace }

/// The current map of an editor and its history. Plain Dart: a Flutter
/// controller or a test drives it; the host decides when to persist.
final class MindMapSession {
  MindMapSession(MindMap map, {EditHistory? history, this.limits = MindMapLimits.standard, this.clock})
      : _map = map,
        history = history ?? EditHistory();

  MindMap _map;
  final EditHistory history;
  final MindMapLimits limits;

  /// When set, each change stamps the map's `updatedAt`.
  final DateTime Function()? clock;
  final _listeners = <void Function(SessionChange)>[];

  MindMap get map => _map;

  void addListener(void Function(SessionChange) l) => _listeners.add(l);
  void removeListener(void Function(SessionChange) l) => _listeners.remove(l);

  void _emit(SessionChange c) {
    for (final l in List.of(_listeners)) {
      l(c);
    }
  }

  /// Applies [edit] and records it for undo. Throws (and changes nothing)
  /// on [EditConflict] or [InvalidMindMapException].
  MindMap apply(Edit edit) {
    if (edit.isEmpty) return _map;
    final before = _map;
    _map = applyEdit(before, edit, limits: limits, now: clock?.call());
    history.record(edit);
    _emit(SessionChange(before: before, after: _map, edit: edit, kind: SessionChangeKind.apply));
    return _map;
  }

  /// Undoes the last edit; false when there is none.
  bool undo() {
    final e = history.popUndo();
    if (e == null) return false;
    final before = _map;
    try {
      _map = applyEdit(before, e.inverse, limits: limits, now: clock?.call());
    } catch (_) {
      history.pushUndo(e);
      rethrow;
    }
    history.pushRedo(e);
    _emit(SessionChange(before: before, after: _map, edit: e.inverse, kind: SessionChangeKind.undo));
    return true;
  }

  bool redo() {
    final e = history.popRedo();
    if (e == null) return false;
    final before = _map;
    try {
      _map = applyEdit(before, e, limits: limits, now: clock?.call());
    } catch (_) {
      history.pushRedo(e);
      rethrow;
    }
    history.pushUndo(e);
    _emit(SessionChange(before: before, after: _map, edit: e, kind: SessionChangeKind.redo));
    return true;
  }

  /// Replaces the map (opened another revision, pulled a newer copy). The
  /// history no longer fits it and is cleared.
  void replace(MindMap map) {
    final before = _map;
    _map = map;
    history.clear();
    _emit(SessionChange(before: before, after: map, edit: Edit(label: 'replace', changes: const []), kind: SessionChangeKind.replace));
  }
}
