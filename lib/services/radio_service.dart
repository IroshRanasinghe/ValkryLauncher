import 'dart:convert';

import 'package:http/http.dart' as http;

import 'extra_bridge.dart';
import 'native_bridge.dart';
import 'settings.dart';

class Station {
  const Station({
    required this.name,
    required this.url,
    this.favicon = '',
    this.country = '',
    this.tags = '',
  });

  factory Station.fromApi(Map<String, dynamic> m) => Station(
    name: (m['name'] as String? ?? '').trim(),
    url: (m['url_resolved'] as String?)?.isNotEmpty == true
        ? m['url_resolved'] as String
        : m['url'] as String? ?? '',
    favicon: m['favicon'] as String? ?? '',
    country: m['countrycode'] as String? ?? '',
    tags: m['tags'] as String? ?? '',
  );

  factory Station.fromSaved(Map<String, String> m) => Station(
    name: m['name'] ?? '',
    url: m['url'] ?? '',
    favicon: m['favicon'] ?? '',
    country: m['country'] ?? '',
  );

  final String name, url, favicon, country, tags;

  Map<String, String> toSaved() => {
    'name': name,
    'url': url,
    'favicon': favicon,
    'country': country,
  };

  PlayItem get playItem =>
      PlayItem(name, RadioService.artist, url, stream: true);
}

/// Internet radio stations from the free radio-browser.info directory.
class RadioService {
  RadioService._();

  /// What our player gives as the artist of a station.
  static const artist = 'Internet radio';

  /// Tests put their own here.
  static http.Client client = http.Client();

  static const _host = 'https://de1.api.radio-browser.info';

  /// Most-played stations, optionally filtered by name and country code.
  static Future<List<Station>> search({
    String name = '',
    String country = '',
  }) async {
    final q = {
      'hidebroken': 'true',
      'order': 'clickcount',
      'reverse': 'true',
      'limit': '80',
      if (name.isNotEmpty) 'name': name,
      if (country.isNotEmpty) 'countrycode': country,
    };
    final uri = Uri.parse(
      '$_host/json/stations/search',
    ).replace(queryParameters: q);
    final r = await client
        .get(uri, headers: {'User-Agent': 'CarLauncher/1.0'})
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) {
      throw Exception('Radio directory error ${r.statusCode}');
    }
    final list = jsonDecode(r.body) as List;
    return [
      for (final m in list)
        if ((m['url_resolved'] ?? m['url'] ?? '').toString().startsWith('http'))
          Station.fromApi(Map<String, dynamic>.from(m as Map)),
    ];
  }

  static List<Station> get favourites =>
      AppSettings.instance.radioFavourites.map(Station.fromSaved).toList();

  static bool isFavourite(Station s) => favourites.any((f) => f.url == s.url);

  static void toggleFavourite(Station s) {
    final list = AppSettings.instance.radioFavourites;
    final i = list.indexWhere((m) => m['url'] == s.url);
    if (i >= 0) {
      list.removeAt(i);
    } else {
      list.add(s.toSaved());
    }
    AppSettings.instance.radioFavourites = list;
  }

  static Station? _lastPlayed;

  /// The station played last (also before the launcher was restarted), or
  /// the first favourite.
  static Station? get lastStation {
    if (_lastPlayed != null) return _lastPlayed;
    final saved = AppSettings.instance.radioLast;
    if (saved != null && (saved['url'] ?? '').isNotEmpty) {
      return Station.fromSaved(saved);
    }
    final favs = favourites;
    return favs.isEmpty ? null : favs.first;
  }

  /// The station logo for what's playing, so music cards show it as the
  /// cover (our player sends no artwork for internet radio).
  static String? logoFor(String title) {
    if (title.isEmpty) return null;
    for (final s in [?_lastPlayed, ...favourites]) {
      if (s.name == title && s.favicon.startsWith('http')) return s.favicon;
    }
    return null;
  }

  /// Whether [s] is what's playing. Our player only tells the name, and the
  /// directory lists some names twice: then it's the one that was tapped.
  static bool isCurrent(Station s, NowPlaying? np) {
    if (np == null || !np.active || np.title != s.name) return false;
    if (np.duration > Duration.zero) return false; // a song of that name
    final last = _lastPlayed;
    return last == null || last.name != s.name || last.url == s.url;
  }

  /// Plays [station]; next/previous step through the favourites, also from a
  /// station that isn't one of them.
  static Future<void> play(Station station) async {
    _lastPlayed = station;
    AppSettings.instance.radioLast = station.toSaved();
    final favs = favourites;
    final i = favs.indexWhere((f) => f.url == station.url);
    if (i >= 0) {
      await Extra.playQueue([for (final f in favs) f.playItem], i);
    } else {
      await Extra.playQueue([
        station.playItem,
        for (final f in favs) f.playItem,
      ], 0);
    }
  }
}
