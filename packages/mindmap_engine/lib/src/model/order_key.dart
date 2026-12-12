/// Fractional order keys for siblings.
///
/// A key is a non-empty string of base-62 digits (`0-9A-Za-z`, compared as
/// plain strings) that does not end in `0`. Between any two different keys
/// there is always another one, so moving a node rewrites only that node's
/// key and never renumbers its siblings. Two edits that each move a
/// different node never touch the same key.
library;

const _digits = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

/// The key given to the first child of a node that has none.
const firstOrderKey = 'V';

/// Maximum length of an order key.
const maxOrderKeyLength = 512;

bool isValidOrderKey(String key) {
  if (key.isEmpty || key.length > maxOrderKeyLength || key.endsWith('0')) return false;
  for (var i = 0; i < key.length; i++) {
    if (!_digits.contains(key[i])) return false;
  }
  return true;
}

int _d(String s, int i) => i < s.length ? _digits.indexOf(s[i]) : 0;

/// A key strictly between [a] and [b]. Null [a] means before every key,
/// null [b] after every key. Throws [ArgumentError] for a malformed key or
/// when `a >= b`.
String orderKeyBetween(String? a, String? b) {
  if (a != null && !isValidOrderKey(a)) throw ArgumentError.value(a, 'a', 'not an order key');
  if (b != null && !isValidOrderKey(b)) throw ArgumentError.value(b, 'b', 'not an order key');
  if (a != null && b != null && a.compareTo(b) >= 0) throw ArgumentError('$a >= $b');
  final lo = a ?? '';
  // Walk digit by digit; `hi` digits default to 62 (one past the last) when b
  // is null or exhausted, which can only happen after a common prefix.
  final out = StringBuffer();
  var i = 0;
  var bounded = b != null;
  while (true) {
    final x = _d(lo, i);
    final y = bounded ? (i < b!.length ? _d(b, i) : 62) : 62;
    if (y - x > 1) {
      // With no upper bound, step by one digit (appending at the end grows a
      // key by one character every ~30 appends, not every ~6).
      final step = !bounded && i < lo.length ? x + 1 : (x + y) ~/ 2;
      out.write(_digits[step]);
      return out.toString();
    }
    // Keep the low digit and continue; once our prefix is below b's prefix
    // the upper bound is gone.
    out.write(_digits[x]);
    if (y > x) bounded = false;
    i++;
    if (out.length > maxOrderKeyLength) {
      throw StateError('order key too long between $a and $b');
    }
  }
}

/// [n] increasing keys, all after [after] (null: from the start).
List<String> orderKeysAfter(String? after, int n) {
  final out = <String>[];
  var prev = after;
  for (var i = 0; i < n; i++) {
    prev = orderKeyBetween(prev, null);
    out.add(prev);
  }
  return out;
}

/// [n] increasing keys strictly between [a] and [b], spread so later
/// inserts stay short.
List<String> orderKeysBetween(String? a, String? b, int n) {
  if (n <= 0) return const [];
  if (n == 1) return [orderKeyBetween(a, b)];
  final mid = orderKeyBetween(a, b);
  final left = orderKeysBetween(a, mid, (n - 1) ~/ 2);
  final right = orderKeysBetween(mid, b, n - 1 - left.length);
  return [...left, mid, ...right];
}

/// Compares siblings: by key, then by id, so equal keys (possible after two
/// hosts merge) still give one fixed order.
int compareByOrder(String keyA, String idA, String keyB, String idB) {
  final c = keyA.compareTo(keyB);
  return c != 0 ? c : idA.compareTo(idB);
}
