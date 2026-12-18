import 'dart:async';

import 'package:flutter/services.dart';

/// A music file found on the device, SD card or a USB drive.
class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.uri,
    required this.folder,
    required this.volume,
  });

  factory Track.fromMap(Map<dynamic, dynamic> m) => Track(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    artist: m['artist'] as String? ?? '',
    album: m['album'] as String? ?? '',
    duration: Duration(milliseconds: (m['duration'] as num?)?.toInt() ?? 0),
    uri: m['uri'] as String,
    folder: m['folder'] as String? ?? '',
    volume: m['volume'] as String? ?? '',
  );

  final String id, title, artist, album, uri, folder, volume;
  final Duration duration;

  /// Names the song for playlists and play counts. Android's own ids change
  /// when a USB drive is scanned again, so they can't be used for that.
  String get key => '$folder|$title|$artist|${duration.inSeconds}';

  PlayItem get playItem => PlayItem(title, artist, uri, key: key);

  /// Internal storage is "external_primary"; anything else is a card / USB.
  bool get removable => volume != 'external_primary' && volume != 'external';
}

/// One item for the launcher's own player.
class PlayItem {
  const PlayItem(
    this.title,
    this.artist,
    this.uri, {
    this.stream = false,
    this.key,
  });

  final String title, artist, uri;
  final bool stream;

  /// Set for music files, so their plays are counted.
  final String? key;

  Map<String, Object?> toMap() => {
    'title': title,
    'artist': artist,
    'uri': uri,
    'stream': stream,
    'key': key,
  };
}

/// Talks to ExtraChannel.kt.
class Extra {
  Extra._();

  static const _ch = MethodChannel('car_launcher/extra');

  static Future<T?> _call<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null; // tests / no native side
    }
  }

  // ---- Equaliser ----
  static Future<Map<String, dynamic>> eqInfo() async {
    final m = await _call<Map<dynamic, dynamic>>('eqInfo');
    return m == null ? {'available': false} : Map<String, dynamic>.from(m);
  }

  static Future<void> eqSet({
    required bool enabled,
    required List<int> levels,
    required int bass,
    required int loud,
  }) => _call('eqSet', {
    'enabled': enabled,
    'levels': levels,
    'bass': bass,
    'loud': loud,
  });

  static Future<List<int>> eqPreset(int index) async =>
      ((await _call<List<dynamic>>('eqPreset', {'index': index})) ?? [])
          .cast<int>();

  // ---- Volume ----
  static Future<(int, int)> volume() async {
    final m = await _call<Map<dynamic, dynamic>>('volume');
    if (m == null) return (0, 15);
    return (m['value'] as int, m['max'] as int);
  }

  static Future<void> setVolume(int v) => _call('setVolume', {'value': v});

  // ---- Player ----
  static Future<bool> musicPermission() async =>
      await _call<bool>('musicPermission') ?? false;

  static Future<bool> hasMusicPermission() async =>
      await _call<bool>('hasMusicPermission') ?? false;

  static Future<List<Track>> musicLibrary() async => [
    for (final m in await _call<List<dynamic>>('musicLibrary') ?? [])
      Track.fromMap(m as Map),
  ];

  static Future<void> playQueue(List<PlayItem> queue, int index) =>
      _call('playQueue', {
        'queue': [for (final q in queue) q.toMap()],
        'index': index,
      });

  /// Carries on with what the launcher's own player played last. False when
  /// it has nothing to carry on with.
  static Future<bool> resumePlayer() async =>
      await _call<bool>('resumePlayer') ?? false;

  /// Times each song ([Track.key]) was played.
  static Future<Map<String, int>> playCounts() async =>
      (await _call<Map<dynamic, dynamic>>('playCounts'))?.cast<String, int>() ??
      {};

  static Future<void> clearPlayCounts() => _call('clearPlayCounts');

  // ---- Visualiser ----
  static Future<bool> hasSoundPermission() async =>
      await _call<bool>('hasSoundPermission') ?? false;
  static Future<bool> soundPermission() async =>
      await _call<bool>('soundPermission') ?? false;

  /// Loudness of 24 pitches, low to high, each 0..1.
  static final Stream<List<double>> soundBars =
      const EventChannel('car_launcher/visualizer')
          .receiveBroadcastStream()
          .map((e) => (e as List).cast<double>())
          .handleError((Object _) {});

  // ---- Problem reports ----
  static Future<List<Map<String, dynamic>>> problems() async => [
    for (final m in await _call<List<dynamic>>('problems') ?? [])
      Map<String, dynamic>.from(m as Map),
  ];

  static Future<void> logProblem(String kind, String text) =>
      _call('logProblem', {'kind': kind, 'text': text});

  static Future<void> clearProblems() => _call('clearProblems');

  static Future<Map<String, String>> deviceInfo() async =>
      (await _call<Map<dynamic, dynamic>>(
        'deviceInfo',
      ))?.cast<String, String>() ??
      {};

  static Future<void> stopPlayer() => _call('stopPlayer');

  // ---- Floating speed ----
  static Future<bool> canOverlay() async =>
      await _call<bool>('canOverlay') ?? false;

  static Future<void> openOverlaySettings() => _call('openOverlaySettings');

  static Future<bool> overlayStart({
    required int limit,
    required int color,
    required int size,
    bool miles = false,
    double factor = 1,
  }) async =>
      await _call<bool>('overlayStart', {
        'limit': limit,
        'color': color,
        'size': size,
        'miles': miles,
        'factor': factor,
      }) ??
      false;

  static Future<void> overlayStop() => _call('overlayStop');

  // ---- Split screen ----
  static Future<bool> launchSplit(String primary, String secondary) async =>
      await _call<bool>('launchSplit', {
        'primary': primary,
        'secondary': secondary,
      }) ??
      false;

  // ---- Widgets ----
  static Future<int?> widgetPick() => _call<int>('widgetPick');

  static Future<void> widgetRemove(int id) => _call('widgetRemove', {'id': id});

  static Future<String?> widgetLabel(int id) =>
      _call<String>('widgetLabel', {'id': id});

  // ---- Files ----
  /// Copies a picked image into the app and returns its path.
  static Future<String?> pickWallpaper() => _call<String>('pickWallpaper');

  /// Copies a picked car photo into the app and returns its path.
  static Future<String?> pickCarImage() => _call<String>('pickCarImage');

  /// Copies a picked fuel QR picture into the app and returns its path.
  static Future<String?> pickFuelQr() => _call<String>('pickFuelQr');

  static Future<bool> deleteFile(String path) async =>
      await _call<bool>('deleteFile', {'path': path}) ?? false;

  static Future<bool> saveDocument(
    String name,
    String text, {
    String type = 'application/json',
  }) async =>
      await _call<bool>('saveDocument', {
        'name': name,
        'text': text,
        'type': type,
      }) ??
      false;

  /// What the head unit is and how its buttons, car signals and cameras
  /// reach the launcher, for the problem report.
  static Future<String?> unitReport() => _call<String>('unitReport');

  /// Head unit log: the keys and unit messages heard lately, oldest first.
  static Future<List<String>> unitHeard() async =>
      ((await _call<List<dynamic>>('unitHeard')) ?? const []).cast<String>();

  static Future<void> unitClear() => _call('unitClear');

  /// Adds a line of the launcher's own to the head unit log.
  static Future<void> unitNote(String text) =>
      _call('unitNote', {'text': text});

  /// Opens each camera once and logs what happened. Done when all were tried.
  static Future<void> unitCameraTest() => _call('unitCameraTest');

  /// Each new head unit log line as it is noted.
  static Stream<String> get unitLog => const EventChannel(
    'car_launcher/unitLog',
  ).receiveBroadcastStream().map((e) => e as String);

  static Future<String?> openDocument() => _call<String>('openDocument');

  /// Lets the driver pick a car file from the seller and unpacks it. Returns
  /// its folder, or null when cancelled; throws [PlatformException] with a
  /// message the driver can read when the file is not a car file.
  static Future<String?> openCarFile() => _call<String>('openCarFile');

  /// Deletes a folder a car file was unpacked into.
  static Future<bool> deleteCarFolder(String path) async =>
      await _call<bool>('deleteCarFolder', {'path': path}) ?? false;

  // ---- Brightness ----
  static Future<bool> canWriteSettings() async =>
      await _call<bool>('canWriteSettings') ?? false;

  static Future<void> openWriteSettings() => _call('openWriteSettings');

  /// 0-255.
  static Future<bool> setBrightness(int v) async =>
      await _call<bool>('setBrightness', {'value': v}) ?? false;

  /// Google Maps can be shown inside the launcher.
  static Future<bool> googleMaps() async =>
      await _call<bool>('googleMaps') ?? false;

  static Future<void> bringToFront() => _call('bringToFront');

  // ---- Sensors ----
  static const _sensors = EventChannel('car_launcher/sensors');

  /// {azimuth, gx, gy} about 10 times a second (empty on units without
  /// sensors).
  /// One stream for everyone: a second one on the same channel would take the
  /// readings away from the first. The sensors run while anyone listens.
  static Stream<Map<String, dynamic>> sensors() => _sensorStream;
  static final _sensorStream = _sensors
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map))
      .handleError((Object _) {});

  // ---- Messages ----
  static Future<void> setMessageSettings({
    required bool popup,
    required int read,
  }) => _call('setMessageSettings', {'popup': popup, 'read': read});

  static Future<bool> openMessage(String key) async =>
      await _call<bool>('openMessage', {'key': key}) ?? false;

  static const _messages = EventChannel('car_launcher/messages');

  /// New messages as {key, package, sender, text}.
  static final Stream<Map<String, dynamic>> messages = _messages
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map))
      .handleError((Object _) {})
      .asBroadcastStream();
}
