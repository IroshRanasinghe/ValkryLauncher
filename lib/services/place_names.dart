import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'route_store.dart';

/// The area name in an OpenStreetMap (Nominatim) answer, or null.
String? parsePlaceName(String body) {
  try {
    final m = jsonDecode(body) as Map<String, dynamic>;
    final a = m['address'];
    if (a is! Map) return null;
    for (final k in const [
      'suburb',
      'village',
      'town',
      'neighbourhood',
      'hamlet',
      'city_district',
      'city',
      'municipality',
      'county',
    ]) {
      final v = a[k];
      if (v is String && v.isNotEmpty) return v;
    }
  } catch (_) {}
  return null;
}

/// Names such as "Nugegoda" for the places drives started and ended. Looked
/// up once per place and kept, at most one question a second as the free
/// OpenStreetMap service asks. Positions are sent rounded to about 100 m.
class PlaceNames extends ChangeNotifier {
  PlaceNames._();

  static final instance = PlaceNames._();

  /// Tests turn this off so nothing is fetched from the internet.
  static bool online = true;

  @visibleForTesting
  static http.Client? client;

  static const _max = 500;

  final _names = <String, String>{};
  final _waiting = <String>[];
  bool _loaded = false, _busy = false;
  DateTime? _failedAt;

  static String _key(double lat, double lng) =>
      '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';

  /// The name if it is known; otherwise null now, and listeners are told
  /// once it has been found.
  String? of(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    final k = _key(lat, lng);
    final known = _names[k];
    if (known != null) return known.isEmpty ? null : known;
    if (!_waiting.contains(k)) _waiting.add(k);
    unawaited(_work());
    return null;
  }

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      if (!_loaded) {
        _names.addAll(await RouteStore.names());
        _loaded = true;
        if (_names.isNotEmpty) notifyListeners();
      }
      final failed = _failedAt;
      if (!online ||
          (failed != null &&
              DateTime.now().difference(failed) < const Duration(minutes: 1))) {
        _waiting.clear(); // asked for again when next shown
        return;
      }
      while (_waiting.isNotEmpty) {
        final k = _waiting.removeLast(); // what was shown last comes first
        if (_names.containsKey(k)) continue;
        final at = k.split(',');
        final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'format': 'jsonv2',
          'zoom': '14',
          'lat': at[0],
          'lon': at[1],
        });
        const headers = {
          'User-Agent': 'CarLauncher/1.0',
          'Accept-Language': 'en',
        };
        final r =
            await (client?.get(uri, headers: headers) ??
                    http.get(uri, headers: headers))
                .timeout(const Duration(seconds: 15));
        if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
        // Places without a name are kept too, so they aren't asked again.
        _names[k] = parsePlaceName(utf8.decode(r.bodyBytes)) ?? '';
        while (_names.length > _max) {
          _names.remove(_names.keys.first);
        }
        await RouteStore.saveNames(_names);
        notifyListeners();
        if (_waiting.isNotEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 1100));
        }
      }
    } catch (_) {
      // Offline or busy: try again later.
      _failedAt = DateTime.now();
      _waiting.clear();
    } finally {
      _busy = false;
    }
  }
}
