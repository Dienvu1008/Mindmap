import 'reference.dart';
import 'style.dart';

/// One topic of a map.
///
/// The hierarchy is [parentId] plus [orderKey] among siblings; the children
/// are derived from those (see `MindMap.childrenOf`), so a node can never be
/// listed under two parents. Values are immutable.
final class MindMapNode {
  MindMapNode({
    required this.id,
    required this.parentId,
    required this.orderKey,
    this.text = '',
    this.notes = '',
    this.style = NodeStyle.empty,
    Iterable<String> tags = const [],
    List<ResourceReference> references = const [],
    Map<String, String> metadata = const {},
  })  : tags = List.unmodifiable(normalizeTags(tags)),
        references = List.unmodifiable(references),
        metadata = Map.unmodifiable(metadata);

  final String id;

  /// Null only for the root.
  final String? parentId;
  final String orderKey;

  /// The topic text; may hold line breaks.
  final String text;

  /// Free text shown in the node's panel, not on the canvas.
  final String notes;
  final NodeStyle style;

  /// Sorted, unique, trimmed.
  final List<String> tags;

  /// In the order they were added; unique by [ResourceReference.key].
  final List<ResourceReference> references;

  /// Small string values for host features and extensions (attachments,
  /// images, presentation order...). Keys are namespaced by convention,
  /// for example `lifeflow.icon` or `x.audio`.
  final Map<String, String> metadata;

  bool get isRoot => parentId == null;

  MindMapNode copyWith({
    String? parentId,
    bool toRoot = false,
    String? orderKey,
    String? text,
    String? notes,
    NodeStyle? style,
    Iterable<String>? tags,
    List<ResourceReference>? references,
    Map<String, String>? metadata,
  }) =>
      MindMapNode(
        id: id,
        parentId: toRoot ? null : parentId ?? this.parentId,
        orderKey: orderKey ?? this.orderKey,
        text: text ?? this.text,
        notes: notes ?? this.notes,
        style: style ?? this.style,
        tags: tags ?? this.tags,
        references: references ?? this.references,
        metadata: metadata ?? this.metadata,
      );

  /// The same content under a new id and place (duplicates, imports).
  MindMapNode cloneAs({required String id, required String? parentId, required String orderKey}) => MindMapNode(
        id: id,
        parentId: parentId,
        orderKey: orderKey,
        text: text,
        notes: notes,
        style: style,
        tags: tags,
        references: references,
        metadata: metadata,
      );

  @override
  bool operator ==(Object other) =>
      other is MindMapNode &&
      other.id == id &&
      other.parentId == parentId &&
      other.orderKey == orderKey &&
      other.text == text &&
      other.notes == notes &&
      other.style == style &&
      _listEq(other.tags, tags) &&
      _listEq(other.references, references) &&
      _mapEq(other.metadata, metadata);

  @override
  int get hashCode => Object.hash(id, parentId, orderKey, text, notes, style, Object.hashAll(tags),
      Object.hashAll(references), Object.hashAllUnordered(metadata.entries.map((e) => Object.hash(e.key, e.value))));

  @override
  String toString() => 'MindMapNode($id, "${text.length > 20 ? '${text.substring(0, 20)}…' : text}")';
}

/// Trimmed, empty ones dropped, unique, sorted.
List<String> normalizeTags(Iterable<String> tags) {
  final s = <String>{for (final t in tags) if (t.trim().isNotEmpty) t.trim()};
  return s.toList()..sort();
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEq(Map<String, String> a, Map<String, String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}
