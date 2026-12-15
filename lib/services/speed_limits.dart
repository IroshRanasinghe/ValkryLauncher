import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'drive_tracker.dart';
import 'settings.dart';

/// Turns an OpenStreetMap "maxspeed" tag into km/h ("60", "50 mph",
/// "LK:urban"...). Returns null when it can't be read.
int? parseMaxspeed(String? tag, {String? highway}) {
  if (tag != null) {
    final m = RegExp(r'(\d+)\s*(mph)?').firstMatch(tag);
    if (m != null) {
      final v = int.parse(m.group(1)!);
      return m.group(2) == null ? v : (v * 1.609).round();
    }
    if (tag.endsWith(':urban')) return 50;
    if (tag.endsWith(':rural')) return 70;
    if (tag.endsWith(':motorway')) return 100;
  }
  // Sri Lankan expressways are 100 km/h even where the tag is missing.
  if (highway == 'motorway') return 100;
  if (highway == 'motorway_link') return 60;
  return null;
}

/// Distance in metres from a point to a polyline (fine for short distances).
double distanceToLine(double lat, double lng, List<(double, double)> line) {
  final kx = 111320 * cos(lat * pi / 180), ky = 110540.0;
  var best = double.infinity;
  for (var i = 0; i < line.length; i++) {
    final ax = (line[i].$2 - lng) * kx, ay = (line[i].$1 - lat) * ky;
    if (line.length == 1) return sqrt(ax * ax + ay * ay);
    if (i == line.length - 1) break;
    final bx = (line[i + 1].$2 - lng) * kx, by = (line[i + 1].$1 - lat) * ky;
    final dx = bx - ax, dy = by - ay;
    final len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : ((-ax * dx - ay * dy) / len).clamp(0.0, 1.0);
    final px = ax + t * dx, py = ay + t * dy;
    best = min(best, sqrt(px * px + py * py));
  }
  return best;
}

/// The speed limit of the road the car is on, from OpenStreetMap.
class SpeedLimits extends ChangeNotifier {
  SpeedLimits._();

  static final instance = SpeedLimits._();

  /// Limit in km/h, or null when the road has none on the map.
  int? limit;
  String? road;
  DateTime? _at;
  double? _qLat, _qLng;
  DateTime? _askedAt;
  bool _busy = false;

  /// The answer still fits where the car is.
  bool get fresh {
    final at = _at, p = DriveTracker.instance.lastPosition;
    if (at == null || p == null || _qLat == null) return false;
    if (DateTime.now().difference(at) > const Duration(minutes: 2)) {
      return false;
    }
    return distanceToLine(p.latitude, p.longitude, [(_qLat!, _qLng!)]) < 400;
  }

  int? get current => fresh ? limit : null;

  void start() => DriveTracker.instance.addListener(_maybeAsk);

  void _maybeAsk() {
    if (!AppSettings.instance.roadLimits || _busy) return;
    final d = DriveTracker.instance;
    final p = d.lastPosition;
    if (p == null || d.speedKmh < 8) return;
    final now = DateTime.now();
    if (_askedAt != null &&
        now.difference(_askedAt!) < const Duration(seconds: 6)) {
      return;
    }
    final moved = _qLat == null
        ? double.infinity
        : distanceToLine(p.latitude, p.longitude, [(_qLat!, _qLng!)]);
    final old =
        _at == null || now.difference(_at!) > const Duration(seconds: 20);
    if (moved < 120 && !old) return;
    _ask(p.latitude, p.longitude);
  }

  Future<void> _ask(double lat, double lng) async {
    _busy = true;
    _askedAt = DateTime.now();
    try {
      const roads =
          'motorway|trunk|primary|secondary|tertiary|unclassified|residential|'
          'living_street|motorway_link|trunk_link|primary_link|secondary_link|'
          'tertiary_link';
      final q =
          '[out:json][timeout:8];way(around:25,$lat,$lng)'
          '[highway~"^($roads)\$"];out tags geom;';
      final r = await http
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            headers: {'User-Agent': 'CarLauncher/1.0'},
            body: {'data': q},
          )
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final ways = (jsonDecode(r.body)['elements'] as List)
          .cast<Map<String, dynamic>>();
      Map<String, dynamic>? best;
      var bestD = double.infinity;
      for (final w in ways) {
        final geom = [
          for (final g
              in (w['geometry'] as List? ?? const [])
                  .cast<Map<String, dynamic>>())
            ((g['lat'] as num).toDouble(), (g['lon'] as num).toDouble()),
        ];
        if (geom.isEmpty) continue;
        final d = distanceToLine(lat, lng, geom);
        if (d < bestD) {
          bestD = d;
          best = w;
        }
      }
      final tags = (best?['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
      limit = parseMaxspeed(
        tags['maxspeed'] as String?,
        highway: tags['highway'] as String?,
      );
      road = (tags['name'] ?? tags['ref']) as String?;
      _at = DateTime.now();
      _qLat = lat;
      _qLng = lng;
      notifyListeners();
    } catch (_) {
      // Offline or the map server is busy: keep the manual limit.
    } finally {
      _busy = false;
    }
  }
}
