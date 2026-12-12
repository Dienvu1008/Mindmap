import 'dart:convert';

import '../model/layout_config.dart';
import '../model/mind_map.dart';
import '../model/node.dart';
import '../model/order_key.dart';
import '../model/reference.dart';
import '../model/relationship.dart';
import '../model/style.dart';
import '../model/theme.dart';
import '../model/validation.dart';
import 'canonical_json.dart';

/// The name in every native file.
const mindMapFormatName = 'lifeflow-mindmap';

/// The format version this engine writes and the newest it reads.
const mindMapFormatVersion = 1;

/// A text that is not a mind map this engine can read (bad JSON, a missing
/// or wrong field, a broken rule). Nothing is returned for it: a map is
/// never read in part.
final class MindMapFormatException implements Exception {
  const MindMapFormatException(this.message, {this.issues = const []});
  final String message;
  final List<MindMapIssue> issues;
  @override
  String toString() => 'MindMapFormatException: $message';
}

/// A map written by a newer engine. It is refused whole, never read in
/// part, so nothing it holds can be lost by an older app saving over it.
final class UnsupportedMindMapVersion implements Exception {
  const UnsupportedMindMapVersion(this.found, this.supported);
  final int found;
  final int supported;
  @override
  String toString() => 'UnsupportedMindMapVersion: version $found, this app reads up to $supported';
}

/// Upgrades the JSON of version [from] to version `from + 1`.
final class MindMapMigration {
  const MindMapMigration(this.from, this.upgrade);
  final int from;
  final Map<String, Object?> Function(Map<String, Object?> json) upgrade;
}

/// Reads and writes the native format.
///
/// The written text is canonical: the same map always gives the same
/// bytes. Fields are in a fixed order, children and relationships are
/// sorted, defaults and empty values are left out, extension data has its
/// keys sorted. A host can therefore compare stored texts to know whether
/// anything changed, and a revision of an unchanged map is never written.
final class MindMapCodec {
  const MindMapCodec({this.limits = MindMapLimits.standard, this.migrations = const [], this.currentVersion = mindMapFormatVersion});

  final MindMapLimits limits;

  /// Upgrades from older format versions, one step each.
  final List<MindMapMigration> migrations;
  final int currentVersion;

  /// The map as canonical JSON. Throws [InvalidMindMapException] when it
  /// breaks a rule: an invalid map is never written.
  String encode(MindMap map, {bool pretty = false}) {
    final issues = validateMindMap(map, limits: limits);
    if (issues.isNotEmpty) throw InvalidMindMapException(issues);
    return canonicalJson(toJson(map), indent: pretty ? '  ' : null);
  }

  /// The JSON value of [map] (not validated).
  Map<String, Object?> toJson(MindMap map) => {
        'format': mindMapFormatName,
        'formatVersion': currentVersion,
        'id': map.id,
        'title': map.title,
        if (map.description.isNotEmpty) 'description': map.description,
        if (map.createdAt != null) 'createdAt': map.createdAt!.toUtc().toIso8601String(),
        if (map.updatedAt != null) 'updatedAt': map.updatedAt!.toUtc().toIso8601String(),
        'layout': map.layout.toJson(),
        'theme': map.theme.toJson(),
        'root': _nodeJson(map, map.rootId),
        if (map.relationships.isNotEmpty)
          'relationships': [
            for (final r in (map.relationships.values.toList()..sort((a, b) => a.id.compareTo(b.id))))
              {
                'id': r.id,
                'source': r.sourceId,
                'target': r.targetId,
                'type': r.type,
                if (r.label.isNotEmpty) 'label': r.label,
                if (!r.style.isEmpty) 'style': r.style.toJson(),
              }
          ],
        if (map.extensions.isNotEmpty) 'extensions': sortedJson(map.extensions),
      };

  Map<String, Object?> _nodeJson(MindMap map, String id) {
    // Built bottom-up without recursion, so depth never meets the stack.
    final order = map.preorder(id).toList();
    final built = <String, Map<String, Object?>>{};
    for (final n in order.reversed) {
      final kids = map.childrenOf(n.id);
      built[n.id] = {
        'id': n.id,
        'key': n.orderKey,
        'text': n.text,
        if (n.notes.isNotEmpty) 'notes': n.notes,
        if (!n.style.isEmpty) 'style': n.style.toJson(),
        if (n.tags.isNotEmpty) 'tags': n.tags,
        if (n.references.isNotEmpty) 'refs': [for (final r in n.references) r.toJson()],
        if (n.metadata.isNotEmpty) 'meta': sortedJson(n.metadata),
        if (kids.isNotEmpty) 'children': [for (final c in kids) built.remove(c.id)!],
      };
    }
    return built[id]!;
  }

  /// Reads a native text. Throws [UnsupportedMindMapVersion] for a newer
  /// format and [MindMapFormatException] for anything malformed.
  MindMap decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw MindMapFormatException('not JSON: ${e.message}');
    }
    if (json is! Map<String, Object?>) throw const MindMapFormatException('a mind map is a JSON object');
    return fromJson(json);
  }

  MindMap fromJson(Map<String, Object?> input) {
    if (input['format'] != mindMapFormatName) throw const MindMapFormatException('not a mind map file');
    final v = input['formatVersion'];
    if (v is! int || v < 1) throw const MindMapFormatException('the format version is missing');
    if (v > currentVersion) throw UnsupportedMindMapVersion(v, currentVersion);
    var json = input;
    for (var at = v; at < currentVersion; at++) {
      final m = migrations.where((m) => m.from == at).firstOrNull;
      if (m == null) throw MindMapFormatException('no upgrade from format version $at');
      json = {...m.upgrade(json), 'formatVersion': at + 1};
    }
    try {
      final map = _parse(json);
      final issues = validateMindMap(map, limits: limits);
      if (issues.isNotEmpty) {
        throw MindMapFormatException('the map breaks ${issues.length} rule(s): ${issues.first}', issues: issues);
      }
      return map;
    } on FormatException catch (e) {
      throw MindMapFormatException(e.message);
    } on TypeError {
      throw const MindMapFormatException('a field has the wrong type');
    }
  }

  static const _topKeys = {
    'format', 'formatVersion', 'id', 'title', 'description', 'createdAt', 'updatedAt', //
    'layout', 'theme', 'root', 'relationships', 'extensions',
  };
  static const _nodeKeys = {'id', 'key', 'text', 'notes', 'style', 'tags', 'refs', 'meta', 'children'};
  static const _relKeys = {'id', 'source', 'target', 'type', 'label', 'style'};

  MindMap _parse(Map<String, Object?> json) {
    onlyKeys(json, _topKeys, 'the map');
    final id = _str(json, 'id'), title = _str(json, 'title');
    final rootJson = json['root'];
    if (rootJson is! Map<String, Object?>) throw const FormatException('the root is missing');
    final nodes = <String, MindMapNode>{};
    String? rootId;
    // Explicit stack: (json, parentId, depth).
    final stack = <(Map<String, Object?>, String?, int)>[(rootJson, null, 0)];
    while (stack.isNotEmpty) {
      final (nj, parent, depth) = stack.removeLast();
      if (depth > limits.maxDepth) throw FormatException('a map is at most ${limits.maxDepth} levels deep');
      if (nodes.length >= limits.maxNodes) throw FormatException('a map has at most ${limits.maxNodes} nodes');
      onlyKeys(nj, _nodeKeys, 'a node');
      final nid = _str(nj, 'id');
      if (nodes.containsKey(nid)) throw FormatException('the node id $nid is used twice');
      final key = _str(nj, 'key');
      if (!isValidOrderKey(key)) throw FormatException('node $nid has a bad order key');
      final style = nj['style'];
      final tags = nj['tags'] ?? const <Object?>[];
      final refs = nj['refs'] ?? const <Object?>[];
      final meta = nj['meta'] ?? const <String, Object?>{};
      if (style != null && style is! Map<String, Object?>) throw FormatException('node $nid: style must be an object');
      if (tags is! List || refs is! List || meta is! Map<String, Object?>) throw FormatException('node $nid: a field has the wrong type');
      final notes = nj['notes'] ?? '';
      if (notes is! String) throw FormatException('node $nid: notes must be text');
      nodes[nid] = MindMapNode(
        id: nid,
        parentId: parent,
        orderKey: key,
        text: _str(nj, 'text', allowEmpty: true),
        notes: notes,
        style: style == null ? NodeStyle.empty : NodeStyle.fromJson(style as Map<String, Object?>),
        tags: [for (final t in tags) t is String ? t : throw FormatException('node $nid: a tag must be text')],
        references: [
          for (final r in refs) r is Map<String, Object?> ? ResourceReference.fromJson(r) : throw FormatException('node $nid: bad reference')
        ],
        metadata: {
          for (final e in meta.entries) e.key: e.value is String ? e.value as String : throw FormatException('node $nid: metadata values are text')
        },
      );
      rootId ??= nid;
      final kids = nj['children'] ?? const <Object?>[];
      if (kids is! List) throw FormatException('node $nid: children must be a list');
      for (final k in kids.reversed) {
        if (k is! Map<String, Object?>) throw FormatException('node $nid: a child must be an object');
        stack.add((k, nid, depth + 1));
      }
    }
    final rels = <String, MindMapRelationship>{};
    final rj = json['relationships'] ?? const <Object?>[];
    if (rj is! List) throw const FormatException('relationships must be a list');
    for (final r in rj) {
      if (r is! Map<String, Object?>) throw const FormatException('a relationship must be an object');
      onlyKeys(r, _relKeys, 'a relationship');
      final rid = _str(r, 'id');
      if (rels.containsKey(rid)) throw FormatException('the relationship id $rid is used twice');
      final label = r['label'] ?? '', style = r['style'];
      if (label is! String) throw const FormatException('a relationship label must be text');
      if (style != null && style is! Map<String, Object?>) throw const FormatException('a relationship style must be an object');
      rels[rid] = MindMapRelationship(
        id: rid,
        sourceId: _str(r, 'source'),
        targetId: _str(r, 'target'),
        type: _str(r, 'type'),
        label: label,
        style: style == null ? RelationshipStyle.empty : RelationshipStyle.fromJson(style as Map<String, Object?>),
      );
    }
    final layout = json['layout'], theme = json['theme'], ext = json['extensions'] ?? const <String, Object?>{};
    if (layout != null && layout is! Map<String, Object?>) throw const FormatException('the layout must be an object');
    if (theme != null && theme is! Map<String, Object?>) throw const FormatException('the theme must be an object');
    if (ext is! Map<String, Object?>) throw const FormatException('extensions must be an object');
    final description = json['description'] ?? '';
    if (description is! String) throw const FormatException('the description must be text');
    return MindMap(
      id: id,
      title: title,
      description: description,
      rootId: rootId!,
      nodes: nodes,
      relationships: rels,
      layout: layout == null ? LayoutConfiguration.standard : LayoutConfiguration.fromJson(layout as Map<String, Object?>),
      theme: theme == null ? MindMapTheme.classic : MindMapTheme.fromJson(theme as Map<String, Object?>),
      createdAt: _time(json, 'createdAt'),
      updatedAt: _time(json, 'updatedAt'),
      extensions: ext,
    );
  }

  static String _str(Map<String, Object?> j, String k, {bool allowEmpty = false}) {
    final v = j[k];
    if (v is! String || (!allowEmpty && v.isEmpty)) throw FormatException('"$k" must be non-empty text');
    return v;
  }

  static DateTime? _time(Map<String, Object?> j, String k) {
    final v = j[k];
    if (v == null) return null;
    if (v is! String) throw FormatException('"$k" must be a time');
    final t = DateTime.tryParse(v);
    if (t == null || !t.isUtc) throw FormatException('"$k" must be a UTC time');
    return t;
  }
}
