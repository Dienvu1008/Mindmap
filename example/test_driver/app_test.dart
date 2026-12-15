// Runs on the host and drives the app on the device (see app.dart).
// Screenshots go to build/device_check/<platform>/; frame-timing summaries
// of panning a 1 001-node map are written next to them.
//
// Node texts are painted on a canvas, not Text widgets. The app (app.dart)
// tells the key of the canvas node showing a text; the test taps that key.
// (A label finder also matches the title bar, which shows the root's text.)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:test/test.dart';

void main() {
  late FlutterDriver d;
  late String platform;
  late Directory out;
  late bool wide;
  const t = Duration(seconds: 20); // per command: a stuck step fails fast

  setUpAll(() async {
    d = await FlutterDriver.connect();
    await d.setSemantics(true);
    platform = await d.requestData('platform');
    out = Directory('build/device_check/$platform')..createSync(recursive: true);
  });
  tearDownAll(() => d.close());

  Future<List<int>> shot(String name) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final png = await d.screenshot();
    File('${out.path}/$name.png').writeAsBytesSync(png);
    return png;
  }

  /// Runs one step; when it fails, a screenshot shows where.
  Future<void> step(String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (_) {
      try {
        await shot('FAIL_$name');
        File('${out.path}/FAIL_$name.nodes.txt').writeAsStringSync(await d.requestData('nodes'));
      } catch (_) {}
      rethrow;
    }
  }

  final canvas = find.byType('MindMapCanvas');
  Future<void> tap(SerializableFinder f) => d.tap(f, timeout: t);

  /// Waits until the canvas shows a node with [text] ([present]) or none
  /// ([present] false); returns its key ('' when absent).
  Future<String> waitNode(String text, {bool present = true}) async {
    final end = DateTime.now().add(t);
    while (true) {
      final key = await d.requestData('node:$text');
      if (key.isNotEmpty == present) return key;
      if (DateTime.now().isAfter(end)) {
        throw StateError('node "$text" ${present ? 'not shown' : 'still shown'} after $t');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> waitNoNode(String text) => waitNode(text, present: false);
  /// A real touch at the middle of the node. (`tap` only takes widgets
  /// that receive hits themselves; the canvas's node semantics do not, the
  /// canvas under them does. A drag of 0 px is a down and an up there.)
  Future<void> touch(SerializableFinder f) => d.scroll(f, 0, 0, const Duration(milliseconds: 40), timeout: t);
  Future<void> tapNode(String text) async => touch(find.byValueKey(await waitNode(text)));
  Future<void> tapTooltip(String s) => tap(find.byTooltip(s));
  Future<void> tapText(String s) => tap(find.text(s));

  /// A command of the toolbar (wide) or of the "More" menu (narrow).
  Future<void> command(String wideTooltip, String narrowMenuText) async {
    if (wide) {
      await tapTooltip(wideTooltip);
    } else {
      await tapTooltip('More');
      await tapText(narrowMenuText);
    }
  }

  const title = 'Kế hoạch du lịch';

  test('create a map, add and edit nodes with the toolbar, undo and redo', () async {
    await step('new_map', () async {
      await d.waitFor(find.text('No maps yet'), timeout: t);
      await tapText('New map');
      await tap(find.byType('TextField'));
      await d.enterText(title, timeout: t);
      await tapText('OK');
      await d.waitFor(find.byType('MindMapEditor'), timeout: t);
      wide = (await d.getBottomRight(find.byType('MindMapEditor'))).dx >= 900;
      await waitNode(title);
    });
    await shot('01_new_map');

    final addChild = wide ? 'Add child (Tab)' : 'Add child';
    for (final text in ['Đặt vé máy bay', 'Khách sạn', 'Lịch trình']) {
      await step('add_$text', () async {
        // The whole map in view, then with the root selected, "add child"
        // each time: three topics.
        await command('Fit to screen', 'Fit to screen');
        await tapNode(title);
        await tapTooltip(addChild);
        await d.waitFor(find.byValueKey('mindmap-inline-editor'), timeout: t);
        // A tap inside the editor must keep it open (placing the caret).
        await tap(find.byValueKey('mindmap-inline-editor'));
        await d.enterText(text, timeout: t);
        // Leaving the editor stores the text: a tap on the root.
        await tapNode(title);
        await waitNode(text);
      });
    }
    await shot('02_three_branches');

    await step('undo_redo', () async {
      await tapTooltip(wide ? 'Undo (Ctrl+Z)' : 'Undo');
      await waitNoNode('Lịch trình');
      await command('Redo (Ctrl+Shift+Z)', 'Redo');
      await waitNode('Lịch trình');
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  Future<void> pick(String what, String item) => step('pick_${what}_$item', () async {
        if (wide) {
          await tapTooltip(what);
        } else {
          await tapTooltip('More');
          await tapText(what);
        }
        // A checked menu item's text sits under an IgnorePointer (the row
        // takes the tap): a real touch on it, not `tap`.
        await touch(find.text(item));
        await d.waitForAbsent(find.text(item), timeout: t); // the menu closed
        await waitNode('Khách sạn');
      });

  test('layouts and themes', () async {
    await pick('Layout', 'Radial');
    await shot('03_radial');
    await pick('Theme', 'dark');
    await shot('04_dark_radial');
    await pick('Layout', 'Both sides');
    await pick('Theme', 'classic');
    await shot('05_balanced_classic');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('export PNG, SVG and PDF', () async {
    final dir = await d.requestData('exportDir');
    for (final (label, ext) in [('PNG image', 'png'), ('SVG image', 'svg'), ('PDF', 'pdf')]) {
      await step('export_$ext', () async {
        await tapTooltip('Export');
        await tapText(label);
        await d.waitFor(find.byType('SnackBar'), timeout: t); // "Exported to <path>"
        await d.waitForAbsent(find.byType('SnackBar'), timeout: t);
      });
      if (platform == 'windows') {
        final f = File('$dir${Platform.pathSeparator}$title.$ext');
        expect(f.existsSync(), isTrue, reason: f.path);
        expect(f.lengthSync(), greaterThan(500));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  Future<void> pan(String name) async {
    final before = await shot('${name}_before');
    final timeline = await d.traceAction(() async {
      for (var i = 0; i < 6; i++) {
        // One direction, a short way: the view moves but stays near the map.
        await d.scroll(canvas, -60, -120, const Duration(milliseconds: 600), timeout: t);
      }
    });
    final s = TimelineSummary.summarize(timeline).summaryJson;
    File('${out.path}/${name}_timeline.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(s));
    // ignore: avoid_print
    print('PAN $platform $name: frames=${s['frame_count']} '
        'build avg=${(s['average_frame_build_time_millis'] as num).toStringAsFixed(1)} p90=${s['90th_percentile_frame_build_time_millis']} '
        'raster avg=${(s['average_frame_rasterizer_time_millis'] as num).toStringAsFixed(1)} p90=${s['90th_percentile_frame_rasterizer_time_millis']} '
        'missed build=${s['missed_frame_build_budget_count']} raster=${s['missed_frame_rasterizer_budget_count']} gc=${s['new_gen_gc_count']}');
    final after = await shot('${name}_after');
    expect(after, isNot(equals(before)), reason: 'panning moved the view');
  }

  test('import a 1 001-node outline: it opens folded; pan it unfolded, folded, without the mini-map', () async {
    await step('import', () async {
      await tap(find.pageBack());
      await d.waitFor(find.text(title), timeout: t);
      final md = StringBuffer('# Large map\n');
      for (var i = 1; i <= 10; i++) {
        md.writeln('- Topic $i');
        for (var j = 1; j <= 99; j++) {
          md.writeln('  - Idea $i.$j');
        }
      }
      await tapTooltip('Import');
      await tap(find.byType('TextField'));
      await d.enterText(md.toString(), timeout: t);
      await tapText('OK');
      await d.waitFor(find.byType('MindMapEditor'), timeout: const Duration(seconds: 30));
      // Opened folded: the topics are on screen, their ideas are not.
      await waitNode('Topic 1');
      await waitNoNode('Idea 1.1');
    });
    await shot('06_large_map_opened');

    // Unfolded first, from the same place as the first measurement.
    await step('expand', () => command('Expand all', 'Expand all'));
    await pan('07_pan_unfolded');

    await step('collapse_fit', () async {
      await command('Collapse all', 'Collapse all');
      await command('Fit to screen', 'Fit to screen');
      await waitNode('Topic 5');
    });
    await pan('08_pan_folded');

    if (!wide) {
      // The same folded map without the mini-map: what the mini-map costs.
      await step('minimap_off', () async {
        await command('Fit to screen', 'Fit to screen');
        await command('', 'Mini-map');
        await d.waitForAbsent(find.bySemanticsLabel('Mini-map'), timeout: t);
      });
      await pan('09_pan_folded_no_minimap');
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
