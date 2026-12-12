import 'style.dart';

/// A semantic link between two nodes, outside the parent-child tree. It
/// may connect nodes of different branches; it never changes the
/// hierarchy.
final class MindMapRelationship {
  const MindMapRelationship({
    required this.id,
    required this.sourceId,
    required this.targetId,
    this.type = 'related',
    this.label = '',
    this.style = RelationshipStyle.empty,
  });

  final String id;
  final String sourceId;
  final String targetId;

  /// A short, host-defined word for what the link means (`related`,
  /// `causes`, `depends-on`, ...).
  final String type;
  final String label;
  final RelationshipStyle style;

  bool touches(String nodeId) => sourceId == nodeId || targetId == nodeId;

  MindMapRelationship copyWith({String? sourceId, String? targetId, String? type, String? label, RelationshipStyle? style}) =>
      MindMapRelationship(
        id: id,
        sourceId: sourceId ?? this.sourceId,
        targetId: targetId ?? this.targetId,
        type: type ?? this.type,
        label: label ?? this.label,
        style: style ?? this.style,
      );

  @override
  bool operator ==(Object other) =>
      other is MindMapRelationship &&
      other.id == id &&
      other.sourceId == sourceId &&
      other.targetId == targetId &&
      other.type == type &&
      other.label == label &&
      other.style == style;

  @override
  int get hashCode => Object.hash(id, sourceId, targetId, type, label, style);
}
