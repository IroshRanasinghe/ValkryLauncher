import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// What a line or area on the map is, in the order it is drawn.
enum MapKind { green, water, stream, rail, path, service, street, road, main }

class MapLabel {
  const MapLabel(this.text, this.x, this.y, this.rank);

  final String text;

  /// 0–1 across the tile.
  final double x, y;

  /// Lower is more important.
  final int rank;
}

/// One square of the map. Points are 0–1 across it, as x, y, x, y…
class MapTile {
  const MapTile(this.shapes, this.labels);

  final Map<MapKind, List<Float32List>> shapes;
  final List<MapLabel> labels;
}

/// Reads a Mapbox vector tile (OpenMapTiles layers), keeping only what the
/// home screen map draws. Throws when [bytes] is not such a tile.
MapTile decodeTile(Uint8List bytes) {
  final shapes = <MapKind, List<Float32List>>{};
  final labels = <MapLabel>[];
  final r = _Reader(bytes);
  while (r.more) {
    final tag = r.varint();
    if (tag == 0x1a) {
      _layer(r.bytes(), shapes, labels);
    } else {
      r.skip(tag);
    }
  }
  return MapTile(shapes, labels);
}

const _layers = {
  'landcover',
  'park',
  'water',
  'waterway',
  'transportation',
  'place',
};

void _layer(
  Uint8List bytes,
  Map<MapKind, List<Float32List>> shapes,
  List<MapLabel> labels,
) {
  var name = '';
  var extent = 4096;
  final features = <Uint8List>[];
  final keys = <String>[];
  final values = <Object?>[];
  final r = _Reader(bytes);
  while (r.more) {
    final tag = r.varint();
    switch (tag) {
      case 0x0a:
        name = utf8.decode(r.bytes());
        if (!_layers.contains(name)) return;
      case 0x12:
        features.add(r.bytes());
      case 0x1a:
        keys.add(utf8.decode(r.bytes()));
      case 0x22:
        values.add(_value(r.bytes()));
      case 0x28:
        extent = r.varint();
      default:
        r.skip(tag);
    }
  }
  if (!_layers.contains(name)) return;

  for (final f in features) {
    final props = <String, Object?>{};
    var type = 0;
    Uint8List? geometry;
    final fr = _Reader(f);
    while (fr.more) {
      final tag = fr.varint();
      switch (tag) {
        case 0x12:
          final tr = _Reader(fr.bytes());
          while (tr.more) {
            final k = tr.varint(), v = tr.varint();
            props[keys[k]] = values[v];
          }
        case 0x18:
          type = fr.varint();
        case 0x22:
          geometry = fr.bytes();
        default:
          fr.skip(tag);
      }
    }
    if (geometry == null) continue;
    if (name == 'place') {
      final label = _label(props, _points(geometry, extent));
      if (label != null) labels.add(label);
      continue;
    }
    final kind = _kind(name, type, props);
    if (kind == null) continue;
    (shapes[kind] ??= []).addAll(_points(geometry, extent));
  }
}

MapKind? _kind(String layer, int type, Map<String, Object?> p) {
  final c = p['class'];
  if (layer == 'transportation') {
    if (type != 2) return null; // squares and platforms
    return switch (c) {
      // Slip roads are drawn like the side roads they lead to.
      'motorway' ||
      'trunk' ||
      'primary' => p['ramp'] == 1 ? MapKind.road : MapKind.main,
      'secondary' || 'tertiary' => MapKind.road,
      'minor' || 'busway' => MapKind.street,
      'service' || 'track' => MapKind.service,
      'path' => MapKind.path,
      'rail' || 'transit' => MapKind.rail,
      _ => null, // ferries, roads being built
    };
  }
  return switch (layer) {
    'water' => type == 3 ? MapKind.water : null,
    'waterway' => type == 2 && p['brunnel'] != 'tunnel' ? MapKind.stream : null,
    'park' => type == 3 ? MapKind.green : null,
    'landcover' =>
      type == 3 && (c == 'grass' || c == 'wood') ? MapKind.green : null,
    _ => null,
  };
}

const _places = {
  'city': 0,
  'town': 1,
  'suburb': 2,
  'village': 2,
  'quarter': 3,
  'neighbourhood': 4,
  'hamlet': 4,
};

MapLabel? _label(Map<String, Object?> p, List<Float32List> at) {
  final rank = _places[p['class']];
  final text = p['name:en'] ?? p['name_en'] ?? p['name:latin'] ?? p['name'];
  if (rank == null || text is! String || text.isEmpty) return null;
  if (at.isEmpty || at.first.length < 2) return null;
  final x = at.first[0], y = at.first[1];
  // Names just outside belong to the next tile, which has them too.
  if (x < 0 || x >= 1 || y < 0 || y >= 1) return null;
  return MapLabel(text, x, y, rank);
}

/// The lines (or rings) of a feature; rings end where they began.
List<Float32List> _points(Uint8List geometry, int extent) {
  final out = <Float32List>[];
  var line = <double>[];
  var x = 0, y = 0;
  void end() {
    if (line.isNotEmpty) out.add(Float32List.fromList(line));
    line = [];
  }

  final r = _Reader(geometry);
  while (r.more) {
    final command = r.varint();
    final count = command >> 3;
    switch (command & 7) {
      case 1 || 2:
        for (var i = 0; i < count; i++) {
          if (command & 7 == 1) end();
          x += r.signed();
          y += r.signed();
          line
            ..add(x / extent)
            ..add(y / extent);
        }
      case 7:
        if (line.length >= 2) line.addAll([line[0], line[1]]);
      default:
        throw const FormatException('Unknown map shape');
    }
  }
  end();
  return out;
}

/// Only text and whole numbers are used; anything else is null.
Object? _value(Uint8List bytes) {
  final r = _Reader(bytes);
  Object? v;
  while (r.more) {
    final tag = r.varint();
    switch (tag) {
      case 0x0a:
        v = utf8.decode(r.bytes());
      case 0x20 || 0x28 || 0x38:
        v = r.varint();
      case 0x30:
        v = r.signed();
      default:
        r.skip(tag);
    }
  }
  return v;
}

class _Reader {
  _Reader(this._b);

  final Uint8List _b;
  int _i = 0;

  bool get more => _i < _b.length;

  int varint() {
    var v = 0, shift = 0;
    while (true) {
      final b = _b[_i++];
      v |= (b & 0x7f) << shift;
      if (b < 0x80) return v;
      shift += 7;
    }
  }

  int signed() {
    final v = varint();
    return (v >> 1) ^ -(v & 1);
  }

  Uint8List bytes() {
    final n = varint();
    final part = Uint8List.sublistView(_b, _i, _i + n);
    _i += n;
    return part;
  }

  void skip(int tag) {
    switch (tag & 7) {
      case 0:
        varint();
      case 1:
        _i += 8;
      case 2:
        bytes();
      case 5:
        _i += 4;
      default:
        throw const FormatException('Not a map tile');
    }
  }
}

/// Where a position falls in the world cut into 2^[zoom] squares a side.
(double, double) tileAt(double lat, double lon, int zoom) {
  final n = math.pow(2, zoom).toDouble();
  final s = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
  return (
    (lon + 180) / 360 * n,
    (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n,
  );
}
