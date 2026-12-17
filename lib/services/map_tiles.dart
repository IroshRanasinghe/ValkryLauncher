import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'vector_tile.dart';

/// A square of the map, ready to draw.
class DrawnTile {
  DrawnTile(MapTile tile)
    : labels = tile.labels,
      paths = {for (final e in tile.shapes.entries) e.key: _path(e.value)};

  final Map<MapKind, Path> paths;
  final List<MapLabel> labels;

  /// Width and height of a square on screen.
  static const size = 1500.0;

  static Path _path(List<Float32List> lines) {
    final p = Path();
    for (final l in lines) {
      p.moveTo(l[0] * size, l[1] * size);
      for (var i = 2; i + 1 < l.length; i += 2) {
        p.lineTo(l[i] * size, l[i + 1] * size);
      }
    }
    return p;
  }
}

/// Street data from OpenFreeMap (free, no key), kept on disk so places
/// driven before still show without internet. Tells listeners when a new
/// square is ready.
class MapTiles extends ChangeNotifier {
  MapTiles._();

  static final instance = MapTiles._();

  /// The most detailed squares there are; closer views enlarge them.
  static const zoom = 14;

  /// Tests turn this off so nothing is fetched from the internet.
  static bool online = true;

  static const _info = 'https://tiles.openfreemap.org/planet';
  static const _inMemory = 16, _onDisk = 600;
  static const _fresh = Duration(days: 30), _retry = Duration(seconds: 30);

  final _tiles = <(int, int), DrawnTile>{};
  final _loading = <(int, int)>{};
  final _failedAt = <(int, int), DateTime>{};
  Timer? _again;
  Future<String>? _address;
  Future<Directory>? _folder;

  /// The square at [x], [y], or null while it is being fetched.
  DrawnTile? tile(int x, int y) {
    final id = (x, y);
    final t = _tiles.remove(id);
    if (t != null) return _tiles[id] = t; // now the most recently used
    final failed = _failedAt[id];
    if (online &&
        !_loading.contains(id) &&
        (failed == null || DateTime.now().difference(failed) >= _retry)) {
      _loading.add(id);
      unawaited(_load(x, y));
    }
    return null;
  }

  @visibleForTesting
  void put(int x, int y, Uint8List bytes) => _keep((x, y), decodeTile(bytes));

  void _keep((int, int) id, MapTile t) {
    _tiles[id] = DrawnTile(t);
    while (_tiles.length > _inMemory) {
      _tiles.remove(_tiles.keys.first);
    }
    notifyListeners();
  }

  Future<void> _load(int x, int y) async {
    final id = (x, y);
    try {
      final file = File('${(await (_folder ??= _open())).path}/$x-$y.pbf');
      Uint8List? old;
      var stale = true;
      if (await file.exists()) {
        old = await file.readAsBytes();
        stale = DateTime.now().difference(await file.lastModified()) > _fresh;
        try {
          _keep(id, await compute(decodeTile, old));
        } catch (_) {
          old = null; // damaged: fetch it again
        }
      }
      if (old != null && !stale) return;
      try {
        final bytes = await _fetch(x, y);
        _keep(id, await compute(decodeTile, bytes));
        // Written aside first: the car can cut the power at any moment.
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes);
        await part.rename(file.path);
      } catch (_) {
        if (old == null) rethrow;
      }
      _failedAt.remove(id);
    } catch (_) {
      _failedAt[id] = DateTime.now();
      // Parked, nothing else redraws the map: ask it to try again.
      _again ??= Timer(_retry + const Duration(seconds: 1), () {
        _again = null;
        notifyListeners();
      });
    } finally {
      _loading.remove(id);
    }
  }

  Future<Uint8List> _fetch(int x, int y) async {
    final address = await (_address ??= _findAddress());
    final url = address
        .replaceFirst('{z}', '$zoom')
        .replaceFirst('{x}', '$x')
        .replaceFirst('{y}', '$y');
    final res = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      _address = null; // the weekly address may have changed
      throw HttpException('Map: ${res.statusCode}');
    }
    return res.bodyBytes;
  }

  /// The address changes every week, when the map is brought up to date.
  Future<String> _findAddress() async {
    try {
      final res = await http
          .get(Uri.parse(_info))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('Map: ${res.statusCode}');
      return ((jsonDecode(res.body) as Map)['tiles'] as List).first as String;
    } catch (_) {
      _address = null;
      rethrow;
    }
  }

  /// The app's cache folder, with the oldest squares cleared out.
  static Future<Directory> _open() async {
    final dir = await Directory(
      '${Directory.systemTemp.path}/street_map',
    ).create(recursive: true);
    final files = [
      await for (final f in dir.list())
        if (f is File) (f, await f.lastModified()),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (f, _) in files.skip(_onDisk)) {
      try {
        await f.delete();
      } catch (_) {}
    }
    return dir;
  }
}
