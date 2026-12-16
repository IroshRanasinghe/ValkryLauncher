import 'dart:convert';

import 'extra_bridge.dart';
import 'settings.dart';

/// A list of songs made by the driver. Songs are kept by [Track.key], so a
/// playlist survives unplugging the USB drive they are on.
class Playlist {
  const Playlist(this.name, this.songs);

  final String name;
  final List<String> songs;

  /// The playlist's songs that are here now, in order.
  List<Track> tracks(List<Track> library) {
    final byKey = {for (final t in library) t.key: t};
    return [for (final k in songs) ?byKey[k]];
  }
}

/// The saved playlists (part of the settings, so backups include them).
class Playlists {
  Playlists._();

  static List<Playlist> get all {
    try {
      return [
        for (final m in jsonDecode(AppSettings.instance.playlistsJson) as List)
          Playlist(m['name'] as String, (m['songs'] as List).cast<String>()),
      ];
    } catch (_) {
      return [];
    }
  }

  static void _save(List<Playlist> list) =>
      AppSettings.instance.playlistsJson = jsonEncode([
        for (final p in list) {'name': p.name, 'songs': p.songs},
      ]);

  static Playlist? find(String name) =>
      all.where((p) => p.name == name).firstOrNull;

  /// False when the name is empty or taken.
  static bool create(String name) {
    if (name.isEmpty || find(name) != null) return false;
    _save([...all, Playlist(name, const [])]);
    return true;
  }

  static bool rename(String from, String to) {
    if (to.isEmpty || find(to) != null) return false;
    _save([for (final p in all) p.name == from ? Playlist(to, p.songs) : p]);
    return true;
  }

  static void delete(String name) => _save([
    for (final p in all)
      if (p.name != name) p,
  ]);

  /// Adds songs that aren't in the playlist yet; returns how many.
  static int add(String name, Iterable<Track> tracks) {
    final p = find(name);
    if (p == null) return 0;
    final songs = {...p.songs, for (final t in tracks) t.key}.toList();
    _save([for (final x in all) x.name == name ? Playlist(name, songs) : x]);
    return songs.length - p.songs.length;
  }

  static void remove(String name, Track track) => _save([
    for (final p in all)
      p.name == name
          ? Playlist(name, [
              for (final k in p.songs)
                if (k != track.key) k,
            ])
          : p,
  ]);
}

/// The 50 songs played most, best first.
List<Track> mostPlayed(List<Track> library, Map<String, int> counts) {
  final played = [
    for (final t in library)
      if ((counts[t.key] ?? 0) > 0) t,
  ];
  played.sort((a, b) {
    final c = counts[b.key]!.compareTo(counts[a.key]!);
    return c != 0 ? c : a.title.compareTo(b.title);
  });
  return played.take(50).toList();
}
