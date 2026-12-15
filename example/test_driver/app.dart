// The example app with the Flutter Driver extension, for checks on a real
// Windows or Android device:
//   flutter drive --target=test_driver/app.dart -d windows
// Maps and exports go to a fresh temporary folder, never to the user's own.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:mindmap_example/main.dart';
import 'package:mindmap_example/store.dart';

/// The canvas's node semantics on screen now: key value -> label. (A
/// node's label alone is not unique: the title bar shows the root's text
/// too, under its own Semantics.)
Map<String, String> canvasNodes() {
  final out = <String, String>{};
  void visit(Element e) {
    final w = e.widget;
    if (w is Semantics && w.key is ValueKey<String>) {
      final k = (w.key! as ValueKey<String>).value;
      if (k.startsWith('mindmap-node-')) out[k] = w.properties.label ?? '';
    }
    e.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return out;
}

void main() {
  final root = Directory.systemTemp.createTempSync('mindmap_drive');
  enableFlutterDriverExtension(handler: (message) async {
    final m = message ?? '';
    // 'node:<text>': the key of the node showing <text>, or '' when none.
    if (m.startsWith('node:')) {
      final text = m.substring(5);
      return canvasNodes().entries.firstWhere((e) => e.value == text, orElse: () => const MapEntry('', '')).key;
    }
    return switch (m) {
      'exportDir' => '${root.path}${Platform.pathSeparator}exports',
      'platform' => Platform.operatingSystem,
      // What a failed step saw: the node labels on the canvas.
      'nodes' => canvasNodes().entries.map((e) => '${e.key}\t${e.value}').join('\n'),
      _ => '',
    };
  });
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MindMapApp(
    store: MapStore(Directory('${root.path}${Platform.pathSeparator}maps')),
    exportDir: Directory('${root.path}${Platform.pathSeparator}exports'),
  ));
}
