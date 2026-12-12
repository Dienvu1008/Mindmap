import 'dart:math';

import 'package:mindmap_engine/mindmap_engine.dart';
import 'package:test/test.dart';

void main() {
  test('a key between two keys sorts between them', () {
    expect(orderKeyBetween(null, null), firstOrderKey);
    final a = orderKeyBetween(null, null);
    final b = orderKeyBetween(a, null);
    final m = orderKeyBetween(a, b);
    expect(a.compareTo(m), lessThan(0));
    expect(m.compareTo(b), lessThan(0));
    final before = orderKeyBetween(null, a);
    expect(before.compareTo(a), lessThan(0));
  });

  test('malformed keys and a >= b are refused', () {
    expect(() => orderKeyBetween('a0', null), throwsArgumentError); // trailing zero
    expect(() => orderKeyBetween('', null), throwsArgumentError);
    expect(() => orderKeyBetween('a!', null), throwsArgumentError);
    expect(() => orderKeyBetween('b', 'a'), throwsArgumentError);
    expect(() => orderKeyBetween('a', 'a'), throwsArgumentError);
    expect(isValidOrderKey('V'), isTrue);
    expect(isValidOrderKey('V0'), isFalse);
  });

  test('property: random inserts keep every key valid, unique and in order', () {
    final rnd = Random(7);
    final keys = <String>[];
    for (var i = 0; i < 3000; i++) {
      final at = keys.isEmpty ? 0 : rnd.nextInt(keys.length + 1);
      final k = orderKeyBetween(at == 0 ? null : keys[at - 1], at == keys.length ? null : keys[at]);
      expect(isValidOrderKey(k), isTrue, reason: k);
      keys.insert(at, k);
    }
    for (var i = 1; i < keys.length; i++) {
      expect(keys[i - 1].compareTo(keys[i]), lessThan(0));
    }
  });

  test('appending stays short (one character about every 30 appends)', () {
    final keys = orderKeysAfter(null, 1000);
    expect(keys.last.length, lessThan(40));
    for (var i = 1; i < keys.length; i++) {
      expect(keys[i - 1].compareTo(keys[i]), lessThan(0));
    }
  });

  test('bulk keys between two keys are spread and short', () {
    final keys = orderKeysBetween('V', 'W', 5000);
    expect(keys, hasLength(5000));
    expect(keys.toSet(), hasLength(5000));
    expect(keys.first.compareTo('V'), greaterThan(0));
    expect(keys.last.compareTo('W'), lessThan(0));
    for (var i = 1; i < keys.length; i++) {
      expect(keys[i - 1].compareTo(keys[i]), lessThan(0));
    }
    expect(keys.map((k) => k.length).reduce(max), lessThan(12));
  });

  test('ties are broken by id', () {
    expect(compareByOrder('V', 'a', 'V', 'b'), lessThan(0));
    expect(compareByOrder('W', 'a', 'V', 'b'), greaterThan(0));
  });
}
