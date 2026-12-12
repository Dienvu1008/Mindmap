import 'dart:convert';

/// Writes JSON with one fixed form: maps in the order given (the codec
/// builds them in a fixed order), except where [sortKeys] asks for sorted
/// keys; no whitespace unless [indent] is set. Only JSON values (null,
/// bool, num, String, List, Map with String keys) are accepted.
String canonicalJson(Object? value, {String? indent, bool sortKeys = false}) {
  final out = StringBuffer();
  _write(out, value, indent, 0, sortKeys);
  return out.toString();
}

/// [value] with the keys of every map sorted, recursively (for host data
/// whose key order is not ours to fix).
Object? sortedJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: sortedJson(value[k])};
  }
  if (value is List) return [for (final v in value) sortedJson(v)];
  return value;
}

void _write(StringBuffer out, Object? v, String? indent, int level, bool sortKeys) {
  if (v == null || v is bool) {
    out.write('$v');
  } else if (v is int) {
    out.write(v);
  } else if (v is double) {
    if (v.isNaN || v.isInfinite) throw ArgumentError('not a JSON number: $v');
    out.write(jsonEncode(v));
  } else if (v is String) {
    out.write(jsonEncode(v));
  } else if (v is List) {
    if (v.isEmpty) {
      out.write('[]');
      return;
    }
    out.write('[');
    for (var i = 0; i < v.length; i++) {
      if (i > 0) out.write(',');
      _newline(out, indent, level + 1);
      _write(out, v[i], indent, level + 1, sortKeys);
    }
    _newline(out, indent, level);
    out.write(']');
  } else if (v is Map) {
    if (v.isEmpty) {
      out.write('{}');
      return;
    }
    final keys = v.keys.map((k) => k is String ? k : throw ArgumentError('a JSON key must be a string')).toList();
    if (sortKeys) keys.sort();
    out.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) out.write(',');
      _newline(out, indent, level + 1);
      out.write(jsonEncode(keys[i]));
      out.write(indent == null ? ':' : ': ');
      _write(out, v[keys[i]], indent, level + 1, sortKeys);
    }
    _newline(out, indent, level);
    out.write('}');
  } else {
    throw ArgumentError('not a JSON value: ${v.runtimeType}');
  }
}

void _newline(StringBuffer out, String? indent, int level) {
  if (indent == null) return;
  out.write('\n');
  for (var i = 0; i < level; i++) {
    out.write(indent);
  }
}
