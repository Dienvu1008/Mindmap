import 'dart:math';

/// Makes new identifiers for nodes, relationships and maps.
///
/// Identifiers are opaque strings, never reused and never changed once an
/// item exists. A host can supply its own scheme (for example UUID v7); the
/// engine only requires uniqueness inside one map and [isValidId].
abstract interface class IdGenerator {
  String newId();
}

/// Random UUID v4 strings from a cryptographically secure source.
class RandomIdGenerator implements IdGenerator {
  RandomIdGenerator([Random? random]) : _random = random ?? Random.secure();
  final Random _random;

  @override
  String newId() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }
}

/// Predictable ids (`n1`, `n2`, ...) for tests, examples and imports that
/// must give the same result for the same input.
class SequentialIdGenerator implements IdGenerator {
  SequentialIdGenerator({this.prefix = 'n', int start = 1}) : _next = start;
  final String prefix;
  int _next;

  @override
  String newId() => '$prefix${_next++}';
}

/// Maximum length of an identifier.
const maxIdLength = 64;

final _idPattern = RegExp(r'^[A-Za-z0-9_.:\-]+$');

/// Ids are 1 to 64 characters of letters, digits and `_ . : -`, so they are
/// safe in JSON, XML attributes, file names and URLs.
bool isValidId(String id) => id.isNotEmpty && id.length <= maxIdLength && _idPattern.hasMatch(id);
