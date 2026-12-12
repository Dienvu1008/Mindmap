// Package boundary check (ADR-0002), in the spirit of LifeFlow's FF-ARCH-01
// and FF-ARCH-04: run from the repository root with
//   dart run tools/check_boundaries.dart
//
// mindmap_engine/lib: no Flutter, dart:ui, dart:io, persistence, state
//   management or LifeFlow package.
// mindmap_flutter/lib: no persistence, state management or LifeFlow
//   package; dart:io only in src/export.dart (PDF compression).
// Both: only the dependencies their pubspec is allowed to list.
import 'dart:io';

const _lifeflow = ['package:foundation/', 'package:domain/', 'package:application/', 'package:infrastructure/', 'package:ui/', 'package:time_kernel/'];
const _storage = ['package:drift', 'package:sqlite3', 'package:supabase', 'package:flutter_riverpod', 'package:riverpod', 'package:provider/', 'package:get/', 'package:bloc', 'package:flutter_bloc'];

final _rules = {
  'packages/mindmap_engine/lib': (forbidden: ['package:flutter/', 'dart:ui', 'dart:io', ..._storage, ..._lifeflow], ioAllowed: <String>{}),
  'packages/mindmap_flutter/lib': (forbidden: ['dart:io', ..._storage, ..._lifeflow], ioAllowed: {'src/export.dart'}),
};

const _allowedDeps = {
  'packages/mindmap_engine/pubspec.yaml': {'xml'},
  'packages/mindmap_flutter/pubspec.yaml': {'flutter', 'mindmap_engine'},
};

void main() {
  final problems = <String>[];
  final importRe = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''', multiLine: true);
  for (final e in _rules.entries) {
    final dir = Directory(e.key);
    if (!dir.existsSync()) {
      problems.add('${e.key} is missing');
      continue;
    }
    for (final f in dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final rel = f.path.replaceAll('\\', '/').split('${e.key}/').last;
      for (final m in importRe.allMatches(f.readAsStringSync())) {
        final uri = m[1]!;
        for (final bad in e.value.forbidden) {
          if (!uri.startsWith(bad)) continue;
          if (bad == 'dart:io' && e.value.ioAllowed.contains(rel)) continue;
          problems.add('${e.key}/$rel imports $uri');
        }
      }
    }
  }
  for (final e in _allowedDeps.entries) {
    final lines = File(e.key).readAsLinesSync();
    var inDeps = false;
    for (final l in lines) {
      if (RegExp(r'^\S').hasMatch(l)) inDeps = l.startsWith('dependencies:');
      final m = RegExp(r'^  ([a-z_0-9]+):').firstMatch(l);
      if (inDeps && m != null && !e.value.contains(m[1])) problems.add('${e.key} depends on ${m[1]} (not in the allowed list)');
    }
  }
  if (problems.isEmpty) {
    stdout.writeln('Boundaries OK: mindmap_engine is pure Dart; mindmap_flutter has no storage, state framework or host imports');
    return;
  }
  stderr.writeln('Boundary check FAILED:');
  for (final p in problems) {
    stderr.writeln('  $p');
  }
  exit(1);
}
