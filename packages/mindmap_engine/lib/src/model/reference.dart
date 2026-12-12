import 'ids.dart';
import 'style.dart' show onlyKeys;

/// A pointer from a node to something outside the map: a document, a task,
/// a web page.
///
/// The engine stores and compares references only. Finding the resource,
/// checking that the person may see it, and opening it are the host's work.
/// The [title] is the title the resource had when it was linked, shown when
/// the host cannot resolve it (missing, no access, offline).
final class ResourceReference {
  const ResourceReference({required this.kind, required this.id, this.title});

  /// The host's name for the type of resource (`document`, `task`, `goal`,
  /// `project`, `event`, `vocabulary`, `flashcard`, `url`, ...).
  final String kind;

  /// The resource's id in the host (for `url`, the address).
  final String id;
  final String? title;

  /// Identity is the kind and the id; the title is only a hint.
  String get key => '$kind:$id';

  static const maxIdLength = 2048;
  static const maxTitleLength = 300;

  String? validate() {
    if (!isValidId(kind) || kind.length > 32) return 'a reference kind is 1 to 32 id characters';
    if (id.isEmpty || id.length > maxIdLength) return 'a reference id is 1 to $maxIdLength characters';
    if (title != null && title!.length > maxTitleLength) return 'a reference title is at most $maxTitleLength characters';
    return null;
  }

  ResourceReference withTitle(String? title) => ResourceReference(kind: kind, id: id, title: title);

  Map<String, Object?> toJson() => {'kind': kind, 'id': id, if (title != null) 'title': title};

  factory ResourceReference.fromJson(Map<String, Object?> json) {
    onlyKeys(json, const {'kind', 'id', 'title'}, 'a reference');
    final kind = json['kind'], id = json['id'], title = json['title'];
    if (kind is! String || id is! String || (title != null && title is! String)) {
      throw const FormatException('a reference needs a kind and an id');
    }
    return ResourceReference(kind: kind, id: id, title: title as String?);
  }

  @override
  bool operator ==(Object other) =>
      other is ResourceReference && other.kind == kind && other.id == id && other.title == title;
  @override
  int get hashCode => Object.hash(kind, id, title);
  @override
  String toString() => 'ResourceReference($key)';
}
