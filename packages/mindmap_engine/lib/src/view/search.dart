import '../model/mind_map.dart';
import '../model/relationship.dart';

/// Where a search looks.
final class SearchOptions {
  const SearchOptions({this.inText = true, this.inNotes = true, this.inTags = false, this.ignoreDiacritics = true, this.tags = const {}});
  final bool inText;
  final bool inNotes;

  /// Also match the query against tags.
  final bool inTags;

  /// `Việt` matches `viet`.
  final bool ignoreDiacritics;

  /// When not empty, only nodes with every one of these tags.
  final Set<String> tags;
}

enum MatchField { text, notes, tag }

final class SearchHit {
  const SearchHit(this.nodeId, this.field, this.start, this.end);
  final String nodeId;
  final MatchField field;

  /// The match in the field's text (code units of the original text).
  final int start;
  final int end;
}

/// Lower case without diacritics, one code unit per code unit of the
/// input, so match positions map back to the original text. Covers Latin,
/// Latin Extended and Vietnamese letters; `đ` folds to `d`.
String foldForSearch(String s) {
  final out = StringBuffer();
  for (final unit in s.codeUnits) {
    // Lower case one unit at a time: a letter whose lower case is longer
    // (for example `İ`) stays as it is, so positions keep matching.
    final lower = String.fromCharCode(unit).toLowerCase();
    final u = lower.length == 1 ? lower.codeUnitAt(0) : unit;
    out.writeCharCode(_fold[u] ?? u);
  }
  return out.toString();
}

final Map<int, int> _fold = () {
  const groups = {
    'a': 'àáâãäåāăąǎạảấầẩẫậắằẳẵặ',
    'c': 'çćĉċč',
    'd': 'ďđ',
    'e': 'èéêëēĕėęěẹẻẽếềểễệ',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐỉị',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏőơǒọỏốồổỗộớờởỡợ',
    'r': 'ŕŗř',
    's': 'śŝşš',
    't': 'ţťŧ',
    'u': 'ùúûüũūŭůűųưǔụủứừửữự',
    'w': 'ŵ',
    'y': 'ýÿŷỳỵỷỹ',
    'z': 'źżž',
  };
  final m = <int, int>{};
  for (final e in groups.entries) {
    for (final u in e.value.codeUnits) {
      m[u] = e.key.codeUnitAt(0);
    }
  }
  return m;
}();

/// Every match of [query] in [map], in tree order (one hit per field per
/// node: the first match). An empty query matches nothing unless tags are
/// asked for, then it lists the tagged nodes.
List<SearchHit> searchMindMap(MindMap map, String query, {SearchOptions options = const SearchOptions()}) {
  final q = query.trim();
  String norm(String s) => options.ignoreDiacritics ? foldForSearch(s) : s.toLowerCase();
  final nq = norm(q);
  final out = <SearchHit>[];
  for (final n in map.preorder()) {
    if (options.tags.isNotEmpty && !options.tags.every(n.tags.contains)) continue;
    if (q.isEmpty) {
      if (options.tags.isNotEmpty) out.add(SearchHit(n.id, MatchField.tag, 0, 0));
      continue;
    }
    if (options.inText) {
      final i = norm(n.text).indexOf(nq);
      if (i >= 0) out.add(SearchHit(n.id, MatchField.text, i, i + q.length));
    }
    if (options.inNotes) {
      final i = norm(n.notes).indexOf(nq);
      if (i >= 0) out.add(SearchHit(n.id, MatchField.notes, i, i + q.length));
    }
    if (options.inTags) {
      for (final t in n.tags) {
        final i = norm(t).indexOf(nq);
        if (i >= 0) {
          out.add(SearchHit(n.id, MatchField.tag, i, i + q.length));
          break;
        }
      }
    }
  }
  return out;
}

/// Every tag used in [map] with how many nodes carry it, by name.
Map<String, int> tagCounts(MindMap map) {
  final out = <String, int>{};
  for (final n in map.nodes.values) {
    for (final t in n.tags) {
      out[t] = (out[t] ?? 0) + 1;
    }
  }
  return Map.fromEntries(out.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
}

/// The nodes to expand so [nodeId] is shown: its collapsed ancestors.
Set<String> ancestorsToExpand(MindMap map, String nodeId, Set<String> collapsed) =>
    {for (final a in map.ancestorsOf(nodeId)) if (collapsed.contains(a.id)) a.id};

enum RelationshipProblem {
  /// An end is not in the map (only in data that was not validated).
  danglingEndpoint,

  /// An end is inside a collapsed branch, so the line is not shown.
  hiddenEndpoint,

  /// The same source, target and type as another relationship.
  duplicate,

  /// It joins a node to its own ancestor, which the tree already shows.
  redundantWithTree,
}

final class RelationshipDiagnostic {
  const RelationshipDiagnostic(this.relationship, this.problem);
  final MindMapRelationship relationship;
  final RelationshipProblem problem;
}

/// Relationships that cannot be shown or say nothing new, by id.
List<RelationshipDiagnostic> diagnoseRelationships(MindMap map, {Set<String> collapsed = const {}}) {
  final out = <RelationshipDiagnostic>[];
  final seen = <String>{};
  final rels = map.relationships.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  bool hidden(String id) => map.ancestorsOf(id).any((a) => collapsed.contains(a.id));
  for (final r in rels) {
    if (!map.contains(r.sourceId) || !map.contains(r.targetId)) {
      out.add(RelationshipDiagnostic(r, RelationshipProblem.danglingEndpoint));
      continue;
    }
    if (!seen.add('${r.sourceId}>${r.targetId}>${r.type}')) out.add(RelationshipDiagnostic(r, RelationshipProblem.duplicate));
    if (hidden(r.sourceId) || hidden(r.targetId)) out.add(RelationshipDiagnostic(r, RelationshipProblem.hiddenEndpoint));
    if (map.isSelfOrAncestor(r.sourceId, r.targetId) || map.isSelfOrAncestor(r.targetId, r.sourceId)) {
      out.add(RelationshipDiagnostic(r, RelationshipProblem.redundantWithTree));
    }
  }
  return out;
}
