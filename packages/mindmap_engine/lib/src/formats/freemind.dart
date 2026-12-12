import 'dart:convert';

import 'package:xml/xml.dart';

import '../edit/branch.dart';
import '../model/ids.dart';
import '../model/reference.dart';
import '../model/style.dart';
import '../model/validation.dart';
import 'report.dart';

/// Reads FreeMind (`.mm`) files, also as written by Freeplane.
///
/// Kept: the text (plain or rich), notes and details, folding, web links
/// (as references), links to other nodes (`arrowlink` and `#ID` links, as
/// relationships), colours, bold and italic, font size, bubble or fork
/// shape, icons (the first known one as the node icon; all of them in
/// metadata `freemind.icons`) and attributes (metadata
/// `freemind.attributes`, as JSON). Reported and not kept: manual
/// positions, clouds, edge styles, hooks, timestamps.
final class FreeMindFormat {
  const FreeMindFormat({this.limits = MindMapLimits.standard});
  final MindMapLimits limits;

  static const _icons = {
    'idea': '💡',
    'help': '❓',
    'yes': '❗',
    'messagebox_warning': '⚠️',
    'stop-sign': '🛑',
    'stop': '🛑',
    'button_ok': '✅',
    'button_cancel': '❌',
    'flag': '🚩',
    'flag-green': '🚩',
    'flag-orange': '🚩',
    'flag-blue': '🚩',
    'flag-pink': '🚩',
    'flag-yellow': '🚩',
    'flag-black': '🚩',
    'bookmark': '🔖',
    'info': 'ℹ️',
    'attach': '📎',
    'clock': '⏰',
    'calendar': '📅',
    'list': '📋',
    'pencil': '✏️',
    'wizard': '🪄',
    'smiley-neutral': '😐',
    'smily_bad': '😞',
    'ksmiletris': '😊',
    'smiley-angry': '😠',
    'smiley-oh': '😮',
    'stop-sign-red': '🛑',
    'go': '🟢',
    'prepare': '🟡',
    'password': '🔑',
    'home': '🏠',
    'male1': '👤',
    'female1': '👤',
    'family': '👪',
    'licq': '🌸',
    'xmag': '🔍',
    'bell': '🔔',
    'up': '⬆️',
    'down': '⬇️',
    'forward': '➡️',
    'back': '⬅️',
    'full-1': '1️⃣',
    'full-2': '2️⃣',
    'full-3': '3️⃣',
    'full-4': '4️⃣',
    'full-5': '5️⃣',
    'full-6': '6️⃣',
    'full-7': '7️⃣',
    'full-8': '8️⃣',
    'full-9': '9️⃣',
    'full-0': '0️⃣',
  };

  static String? _attr(XmlElement e, String name) {
    for (final a in e.attributes) {
      if (a.name.local.toUpperCase() == name) return a.value;
    }
    return null;
  }

  static String _name(XmlElement e) => e.name.local.toLowerCase();

  /// Plain text of an embedded HTML body: block elements and `<br>` become
  /// line breaks.
  static String _htmlText(XmlElement e) {
    final out = StringBuffer();
    void walk(XmlNode n) {
      if (n is XmlText || n is XmlCDATA) {
        out.write(n.value!.replaceAll(RegExp(r'\s+'), ' '));
      } else if (n is XmlElement) {
        final tag = _name(n);
        if (tag == 'head' || tag == 'style' || tag == 'script') return;
        final block = const {'p', 'div', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'tr'}.contains(tag);
        if (tag == 'br') out.write('\n');
        if (block && out.isNotEmpty && !out.toString().endsWith('\n')) out.write('\n');
        if (tag == 'li') out.write('• ');
        for (final c in n.children) {
          walk(c);
        }
        if (block && !out.toString().endsWith('\n')) out.write('\n');
      }
    }

    walk(e);
    return out.toString().split('\n').map((l) => l.trim()).join('\n').trim();
  }

  ImportResult import(String source, {IdGenerator? ids, String? fallbackTitle}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(source);
    } on XmlException catch (e) {
      throw MindMapImportException('freemind.xml', 'not readable XML: ${e.message}');
    }
    final mapEl = doc.rootElement;
    if (_name(mapEl) != 'map') throw const MindMapImportException('freemind.root', 'not a FreeMind file');
    final tops = mapEl.childElements.where((e) => _name(e) == 'node').toList();
    if (tops.isEmpty) throw const MindMapImportException('freemind.empty', 'the file has no nodes');
    final count = mapEl.findAllElements('node').length + mapEl.findAllElements('NODE').length;
    if (count > limits.maxNodes) {
      throw MindMapImportException('import.tooLarge', 'the file has $count nodes; a map has at most ${limits.maxNodes}');
    }
    final notes = NoteCollector();
    if (tops.length > 1) notes.add(NoteLevel.info, 'freemind.manyRoots', 'several root nodes were put under one root');
    for (final e in mapEl.childElements) {
      if (_name(e) != 'node') notes.add(NoteLevel.warning, 'freemind.mapElement', 'map settings (${_name(e)}) were not kept');
    }

    final links = <BranchRelationshipSpec>[];
    final collapsed = <String>{};
    var anon = 0;
    final seenKeys = <String>{};

    BranchSpec read(XmlElement e, int depth) {
      if (depth > limits.maxDepth + 1) {
        throw MindMapImportException('import.tooDeep', 'the map is deeper than ${limits.maxDepth} levels');
      }
      var key = _attr(e, 'ID') ?? '_anon${anon++}';
      if (!seenKeys.add(key)) {
        notes.add(NoteLevel.warning, 'freemind.duplicateId', 'two nodes had the same id; links to the second one were not kept');
        key = '_anon${anon++}';
        seenKeys.add(key);
      }
      var text = _attr(e, 'TEXT') ?? '';
      final noteParts = <String>[];
      final refs = <ResourceReference>[];
      final meta = <String, String>{};
      final icons = <String>[];
      final attributes = <List<String>>[];
      var style = NodeStyle.empty;
      final children = <BranchSpec>[];

      if (_attr(e, 'FOLDED')?.toLowerCase() == 'true') collapsed.add(key);
      final link = _attr(e, 'LINK');
      if (link != null && link.isNotEmpty) {
        if (link.startsWith('#')) {
          links.add(BranchRelationshipSpec(sourceKey: key, targetKey: link.substring(1), type: 'link'));
        } else if (link.length <= ResourceReference.maxIdLength) {
          refs.add(ResourceReference(kind: 'url', id: link));
        } else {
          notes.add(NoteLevel.warning, 'freemind.longLink', 'a link longer than ${ResourceReference.maxIdLength} characters was left out');
        }
      }
      ArgbColor? color(String? hex) {
        final m = hex == null ? null : RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex);
        return m == null ? null : ArgbColor(0xFF000000 | int.parse(m[1]!, radix: 16));
      }

      style = style.copyWith(textColor: color(_attr(e, 'COLOR')), backgroundColor: color(_attr(e, 'BACKGROUND_COLOR')));
      switch (_attr(e, 'STYLE')?.toLowerCase()) {
        case 'bubble':
          style = style.copyWith(shape: NodeShape.roundedRectangle);
        case 'fork':
          style = style.copyWith(shape: NodeShape.underline);
        case null || 'as_parent' || 'combined':
          break;
        default:
          notes.add(NoteLevel.warning, 'freemind.nodeStyle', 'a node style FreeMind names was not kept');
      }
      for (final a in const ['HGAP', 'VGAP', 'VSHIFT', 'VSHIFT_QUANTITY', 'POSITION']) {
        if (_attr(e, a) != null) notes.add(NoteLevel.info, 'freemind.position', 'manual node positions were not kept; the layout places nodes');
      }
      if (_attr(e, 'CREATED') != null || _attr(e, 'MODIFIED') != null) {
        notes.add(NoteLevel.info, 'freemind.times', 'creation and change times of nodes were not kept');
      }

      for (final c in e.childElements) {
        switch (_name(c)) {
          case 'node':
            children.add(read(c, depth + 1));
          case 'richcontent':
            final type = (_attr(c, 'TYPE') ?? 'NODE').toUpperCase();
            final plain = _htmlText(c);
            if (type == 'NODE') {
              text = plain;
              notes.add(NoteLevel.info, 'freemind.richText', 'rich text was kept as plain text');
            } else {
              noteParts.add(plain);
            }
          case 'arrowlink':
            final dest = _attr(c, 'DESTINATION');
            if (dest != null) links.add(BranchRelationshipSpec(sourceKey: key, targetKey: dest));
          case 'icon':
            final b = _attr(c, 'BUILTIN');
            if (b != null) icons.add(b);
          case 'font':
            if (_attr(c, 'BOLD')?.toLowerCase() == 'true') style = style.copyWith(bold: true);
            if (_attr(c, 'ITALIC')?.toLowerCase() == 'true') style = style.copyWith(italic: true);
            final size = int.tryParse(_attr(c, 'SIZE') ?? '');
            if (size != null && size != 12) style = style.copyWith(fontScale: (size * 100 / 12).round().clamp(50, 400));
            if (_attr(c, 'NAME') != null) notes.add(NoteLevel.info, 'freemind.font', 'font names were not kept');
          case 'attribute':
            final n = _attr(c, 'NAME'), v = _attr(c, 'VALUE');
            if (n != null) attributes.add([n, v ?? '']);
          case 'edge':
            notes.add(NoteLevel.warning, 'freemind.edge', 'edge styles were not kept; the theme draws the lines');
          case 'cloud':
            notes.add(NoteLevel.warning, 'freemind.cloud', 'clouds were not kept');
          case 'linktarget':
            break; // the other end of an arrowlink, read there
          default:
            notes.add(NoteLevel.warning, 'freemind.element', 'an element FreeMind uses (${_name(c)}) was not kept');
        }
      }
      if (icons.isNotEmpty) {
        meta['freemind.icons'] = icons.join(',');
        final known = icons.map((i) => _icons[i]).whereType<String>().firstOrNull;
        if (known != null) style = style.copyWith(icon: known);
        notes.add(NoteLevel.info, 'freemind.icons', 'icons were kept in metadata; the first known one is shown');
      }
      if (attributes.isNotEmpty) {
        final json = jsonEncode(attributes);
        if (json.length <= limits.maxMetadataValueLength) {
          meta['freemind.attributes'] = json;
        } else {
          noteParts.add([for (final a in attributes) '${a[0]}: ${a[1]}'].join('\n'));
        }
        notes.add(NoteLevel.info, 'freemind.attributes', 'node attributes were kept in metadata');
      }
      return BranchSpec(
        key: key,
        text: text,
        notes: noteParts.where((p) => p.isNotEmpty).join('\n\n'),
        style: style,
        references: refs,
        metadata: meta,
        children: children,
      );
    }

    final BranchSpec root =
        tops.length == 1 ? read(tops.single, 0) : BranchSpec(text: fallbackTitle ?? 'Map', children: [for (final t in tops) read(t, 1)]);
    final (map, folded) = mindMapFromBranch(
      root,
      title: root.text.split('\n').first.isEmpty ? (fallbackTitle ?? 'Map') : root.text.split('\n').first,
      relationships: links,
      collapsedKeys: collapsed,
      ids: ids,
      limits: limits,
      notes: notes,
    );
    return ImportResult(map, collapsed: folded, notes: notes.notes);
  }
}
