import 'dart:math';

import 'speed_limits.dart' show distanceToLine;

/// A point on a route: latitude, longitude.
typedef GeoPoint = (double, double);

double metersBetween(GeoPoint a, GeoPoint b) => distanceToLine(a.$1, a.$2, [b]);

/// Drops points that don't change the shape of the line by more than
/// [tolerance] metres (Douglas-Peucker). The first and last point always stay.
List<GeoPoint> simplifyRoute(List<GeoPoint> line, {double tolerance = 3}) {
  if (line.length < 3) return [...line];
  final keep = List.filled(line.length, false);
  keep.first = keep.last = true;
  final todo = [(0, line.length - 1)];
  while (todo.isNotEmpty) {
    final (from, to) = todo.removeLast();
    var far = 0.0, at = -1;
    for (var i = from + 1; i < to; i++) {
      final d = distanceToLine(line[i].$1, line[i].$2, [line[from], line[to]]);
      if (d > far) (far, at) = (d, i);
    }
    if (at >= 0 && far > tolerance) {
      keep[at] = true;
      todo
        ..add((from, at))
        ..add((at, to));
    }
  }
  return [
    for (var i = 0; i < line.length; i++)
      if (keep[i]) line[i],
  ];
}

/// Google's "encoded polyline" text: about 5 letters a point.
String encodeRoute(List<GeoPoint> line) {
  final out = StringBuffer();
  void put(int v) {
    var n = v < 0 ? ~(v << 1) : v << 1;
    while (n >= 0x20) {
      out.writeCharCode((0x20 | (n & 0x1f)) + 63);
      n >>= 5;
    }
    out.writeCharCode(n + 63);
  }

  var lat = 0, lng = 0;
  for (final p in line) {
    final a = (p.$1 * 1e5).round(), o = (p.$2 * 1e5).round();
    put(a - lat);
    put(o - lng);
    (lat, lng) = (a, o);
  }
  return out.toString();
}

/// The points of an [encodeRoute] text; a damaged one gives what can be read.
List<GeoPoint> decodeRoute(String text) {
  final out = <GeoPoint>[];
  var i = 0, lat = 0, lng = 0;
  int? next() {
    var shift = 0, v = 0;
    while (i < text.length) {
      final b = text.codeUnitAt(i++) - 63;
      if (b < 0 || shift > 30) return null;
      v |= (b & 0x1f) << shift;
      shift += 5;
      if (b < 0x20) return (v & 1) == 1 ? ~(v >> 1) : v >> 1;
    }
    return null;
  }

  while (i < text.length) {
    final a = next(), o = next();
    if (a == null || o == null) break;
    lat += a;
    lng += o;
    out.add((lat / 1e5, lng / 1e5));
  }
  return out;
}

/// Collects the route of the drive in progress from GPS positions.
class RouteRecorder {
  RouteRecorder([String saved = '']) : _line = decodeRoute(saved) {
    _tidy = max(0, _line.length - 1);
  }

  List<GeoPoint> _line;

  /// Everything before this index is already simplified.
  int _tidy = 0;
  DateTime? _at;

  List<GeoPoint> get points => List.unmodifiable(_line);

  /// Ignores weak positions, GPS jumps and steps too small to matter.
  void add(double lat, double lng, double accuracy, DateTime at) {
    if (accuracy > 40) return;
    final p = (lat, lng);
    if (_line.isNotEmpty) {
      final m = metersBetween(_line.last, p);
      if (m < 5) return;
      final last = _at;
      if (last != null) {
        final s = max(1.0, at.difference(last).inMilliseconds / 1000);
        if (m / s > 70) return; // over 250 km/h
      }
    }
    _line.add(p);
    _at = at;
    if (_line.length - _tidy > 200) _simplify();
  }

  void _simplify() {
    _line = [..._line.take(_tidy), ...simplifyRoute(_line.sublist(_tidy))];
    // The last point starts the next stretch. An empty route (no usable GPS
    // fix yet) has none: -1 here made the next save throw a RangeError.
    _tidy = max(0, _line.length - 1);
  }

  String encode() {
    _simplify();
    return encodeRoute(_line);
  }
}
