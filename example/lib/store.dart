import 'dart:convert';
import 'dart:io';

import 'package:mindmap_flutter/mindmap_flutter.dart';

class StoredMap {
  const StoredMap(this.map, this.modified);
  final MindMap map;
  final DateTime modified;
}

/// Maps as canonical JSON files in one folder, written atomically (to a
/// temporary file, then renamed), each with its device view state beside
/// it. A file this app cannot read (damaged, or from a newer version) is
/// never written over: it is listed as unreadable and left alone.
class MapStore {
  MapStore(this.dir);
  final Directory dir;
  final _views = <String, MindMapViewState>{};
  static const _codec = MindMapCodec();

  File _file(String id) => File('${dir.path}${Platform.pathSeparator}$id.mindmap.json');
  File _view(String id) => File('${dir.path}${Platform.pathSeparator}$id.view.json');

  Future<({List<StoredMap> maps, List<String> unreadable})> list() async {
    await dir.create(recursive: true);
    final maps = <StoredMap>[];
    final bad = <String>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.mindmap.json')) continue;
      try {
        final m = _codec.decode(await f.readAsString());
        maps.add(StoredMap(m, await f.lastModified()));
        final v = _view(m.id);
        if (await v.exists()) _views[m.id] = MindMapViewState.fromJson(jsonDecode(await v.readAsString()));
      } on Exception {
        bad.add(f.uri.pathSegments.last);
      }
    }
    maps.sort((a, b) => b.modified.compareTo(a.modified));
    return (maps: maps, unreadable: bad);
  }

  Future<void> save(MindMap map) async {
    await dir.create(recursive: true);
    final target = _file(map.id);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(_codec.encode(map), flush: true);
    await tmp.rename(target.path);
  }

  MindMapViewState? loadView(String id) => _views[id];

  Future<void> saveView(String id, MindMapViewState v) async {
    _views[id] = v;
    await _view(id).writeAsString(jsonEncode(v.toJson()));
  }

  /// Moves the map's file to `trash/` (nothing is deleted for good here).
  Future<void> trash(String id) async {
    final t = Directory('${dir.path}${Platform.pathSeparator}trash');
    await t.create(recursive: true);
    final f = _file(id);
    if (await f.exists()) await f.rename('${t.path}${Platform.pathSeparator}$id.mindmap.json');
    final v = _view(id);
    if (await v.exists()) await v.delete();
  }
}
