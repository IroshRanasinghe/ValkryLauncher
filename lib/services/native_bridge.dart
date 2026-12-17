import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_nav.dart';

class AppInfo {
  AppInfo({
    required this.label,
    required this.package,
    required this.icon,
    this.system = false,
    this.category = -1,
  });

  final String label;
  final String package;
  final Uint8List icon;

  /// Came with the device rather than installed by the user.
  final bool system;

  /// Android's app category (ApplicationInfo.CATEGORY_*), -1 if unknown.
  final int category;

  static const categoryAudio = 1;
  static const categoryVideo = 2;
  static const categoryMaps = 6;
}

class NowPlaying {
  const NowPlaying({
    this.access = false,
    this.active = false,
    this.title = '',
    this.artist = '',
    this.playing = false,
    this.package,
    this.art,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1,
    this.canSeek = false,
    this.receivedAt,
  });

  factory NowPlaying.fromMap(dynamic raw) {
    final m = Map<String, dynamic>.from(raw as Map);
    return NowPlaying(
      access: m['access'] == true,
      active: m['active'] == true,
      title: (m['title'] as String?) ?? '',
      artist: (m['artist'] as String?) ?? '',
      playing: m['playing'] == true,
      package: m['package'] as String?,
      art: m['art'] as Uint8List?,
      position: Duration(milliseconds: (m['position'] as num?)?.toInt() ?? 0),
      duration: Duration(milliseconds: (m['duration'] as num?)?.toInt() ?? 0),
      speed: (m['speed'] as num?)?.toDouble() ?? 1,
      canSeek: m['canSeek'] == true,
      receivedAt: DateTime.now(),
    );
  }

  final bool access;
  final bool active;
  final String title;
  final String artist;
  final bool playing;
  final String? package;
  final Uint8List? art;
  final Duration position;
  final Duration duration;
  final double speed;

  /// The player lets others jump to another part of the song.
  final bool canSeek;
  final DateTime? receivedAt;

  /// Playback position right now (keeps moving while playing).
  Duration get currentPosition {
    var p = position;
    final at = receivedAt;
    if (playing && at != null) {
      p += DateTime.now().difference(at) * speed;
    }
    if (duration > Duration.zero && p > duration) return duration;
    return p;
  }
}

/// Next turn from a navigation app's notification (Google Maps, Waze, ...).
class NavInfo {
  const NavInfo({
    this.active = false,
    this.package,
    this.title = '',
    this.text = '',
    this.sub = '',
    this.arrow,
  });

  factory NavInfo.fromMap(dynamic raw) {
    final m = Map<String, dynamic>.from(raw as Map);
    if (m['active'] == false) return const NavInfo();
    return NavInfo(
      active: true,
      package: m['package'] as String?,
      title: (m['title'] as String?) ?? '',
      text: (m['text'] as String?) ?? '',
      sub: (m['sub'] as String?) ?? '',
      arrow: m['arrow'] as Uint8List?,
    );
  }

  final bool active;
  final String? package;

  /// Usually the distance to the turn, e.g. "300 m".
  final String title;

  /// Usually the instruction or road name.
  final String text;

  /// ETA line when the app provides one.
  final String sub;

  /// Turn arrow image drawn by the navigation app.
  final Uint8List? arrow;
}

/// Talks to the Kotlin side (MainActivity.kt).
class NativeBridge {
  NativeBridge._();

  static const _system = MethodChannel('car_launcher/system');
  static const _media = EventChannel('car_launcher/media');
  static const _nav = EventChannel('car_launcher/nav');
  static const _car = EventChannel('car_launcher/car');

  /// Called when the head unit turns on with the car (see CarStart).
  static void onCarStart(VoidCallback handler) {
    _carStart = handler;
    _listen();
  }

  /// A phone connected over Bluetooth, or a USB device was plugged in.
  static void onPhoneLink(void Function(Map<String, dynamic>) handler) {
    _phoneLink = handler;
    _listen();
  }

  /// The Home button was pressed (also when the launcher is already open).
  static void onHome(VoidCallback handler) {
    _home = handler;
    _listen();
  }

  static VoidCallback? _home;
  static VoidCallback? _carStart;
  static void Function(Map<String, dynamic>)? _phoneLink;

  static void _listen() => _system.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'carStart':
        _carStart?.call();
      case 'home':
        _home?.call();
      case 'phoneLink':
        _phoneLink?.call(Map<String, dynamic>.from(call.arguments as Map));
    }
  });

  /// 'start' when the car was started, 'wake' after a short stop, otherwise
  /// null. Each start is told only once.
  static Future<String?> consumeCarStart() =>
      _system.invokeMethod<String>('consumeCarStart');

  /// False while the unit's boot logo may still cover the screen.
  static Future<bool> screenReady() async =>
      await _system.invokeMethod<bool>('screenReady') ?? true;

  static List<AppInfo>? _apps;

  static Future<List<AppInfo>> apps({bool refresh = false}) async {
    if (_apps != null && !refresh) return _apps!;
    final raw = await _system.invokeListMethod<dynamic>('getApps') ?? [];
    _apps = raw.map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      return AppInfo(
        label: m['label'] as String,
        package: m['package'] as String,
        icon: m['icon'] as Uint8List,
        system: m['system'] == true,
        category: (m['category'] as num?)?.toInt() ?? -1,
      );
    }).toList();
    // The launcher's own player screens show up like apps.
    for (final e in builtinApps.entries) {
      try {
        final icon = await rootBundle.load(e.value.$2);
        _apps!.add(
          AppInfo(
            label: e.value.$1,
            package: e.key,
            icon: icon.buffer.asUint8List(),
            category: AppInfo.categoryAudio,
          ),
        );
      } catch (_) {}
    }
    _apps!.sort(
      (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    return _apps!;
  }

  static AppInfo? findApp(String? package) {
    if (package == null) return null;
    for (final a in _apps ?? const <AppInfo>[]) {
      if (a.package == package) return a;
    }
    return null;
  }

  static Future<bool> launch(String package) async {
    final builtin = builtinApps[package];
    if (builtin != null) {
      final nav = appNavigator.currentState;
      if (nav == null) return false;
      nav.push(MaterialPageRoute<void>(builder: builtin.$3));
      return true;
    }
    return await _system.invokeMethod<bool>('launch', {'package': package}) ??
        false;
  }

  static Future<void> appInfo(String package) =>
      _system.invokeMethod('appInfo', {'package': package});

  static Future<bool> hasNotificationAccess() async =>
      await _system.invokeMethod<bool>('hasNotificationAccess') ?? false;

  /// Opens a link such as a `geo:` map search. False if nothing handles it.
  static Future<bool> openUri(String uri) async =>
      await _system.invokeMethod<bool>('openUri', {'uri': uri}) ?? false;

  static Future<bool> isDefaultHome() async =>
      await _system.invokeMethod<bool>('isDefaultHome') ?? false;

  static Future<void> openNotificationAccess() =>
      _system.invokeMethod('openNotificationAccess');

  static Future<void> openSystemSettings() =>
      _system.invokeMethod('openSystemSettings');

  static Future<void> openBluetoothSettings() =>
      _system.invokeMethod('openBluetoothSettings');

  static Future<void> openHomeSettings() =>
      _system.invokeMethod('openHomeSettings');

  /// Sends play / pause / toggle / next / previous. False when nothing can play.
  static Future<bool> mediaCommand(String command) async =>
      await _system.invokeMethod<bool>('mediaCommand', {'command': command}) ??
      false;

  /// Jumps to another part of the song that is on.
  static Future<void> mediaSeek(Duration to) =>
      _system.invokeMethod('mediaSeek', {'position': to.inMilliseconds});

  /// Opens what is playing: the other app, or the own player's screen (then
  /// Android answers with its name, such as "builtin:radio").
  static Future<void> openMediaApp() async {
    final own = await _system.invokeMethod<Object>('openMediaApp');
    if (own is String) await launch(own);
  }

  static Future<void> beep() => _system.invokeMethod('beep');

  /// A short parking-sensor style tick.
  static Future<void> tick() => _system.invokeMethod('tick');

  // ---- Car link (Bluetooth OBD adapter / door module) ----

  /// Asks for the Bluetooth permission (Android 12+). True when granted.
  static Future<bool> btPermission() async =>
      await _system.invokeMethod<bool>('btPermission') ?? false;

  /// Paired Bluetooth devices as {name, address}.
  static Future<List<Map<String, String>>> btDevices() async {
    final raw = await _system.invokeListMethod<dynamic>('btDevices') ?? [];
    return [for (final d in raw) Map<String, String>.from(d as Map)];
  }

  static Future<bool> carLinkConnect({
    required String address,
    required String mode,
    List<String> doorQuery = const [],
    List<String> doorRestore = const [],
    List<String> hybridQuery = const [],
  }) async =>
      await _system.invokeMethod<bool>('carLinkConnect', {
        'address': address,
        'mode': mode,
        'doorQuery': doorQuery,
        'doorRestore': doorRestore,
        'hybridQuery': hybridQuery,
      }) ??
      false;

  static Future<void> carLinkDisconnect() =>
      _system.invokeMethod('carLinkDisconnect');

  /// Raw command to the OBD adapter, e.g. "ATRV". Returns its reply.
  static Future<String> carLinkSend(String command) async =>
      await _system.invokeMethod<String>('carLinkSend', {'command': command}) ??
      '';

  /// State changes and readings from the car link, as raw maps.
  static final Stream<Map<String, dynamic>> car = _latest(
    _car.receiveBroadcastStream().map(
      (e) => Map<String, dynamic>.from(e as Map),
    ),
  );

  static final Stream<NavInfo> nav = _latest(
    _nav.receiveBroadcastStream().map(NavInfo.fromMap),
  );

  static final Stream<NowPlaying> nowPlaying = _latest(
    _media.receiveBroadcastStream().map(NowPlaying.fromMap),
  );

  /// Shares one native subscription and replays the latest value to each new
  /// listener, so a widget built later (e.g. after switching layout) shows
  /// the current state straight away instead of waiting for the next change.
  static Stream<T> _latest<T>(Stream<T> source) {
    T? last;
    final hub = StreamController<T>.broadcast();
    source.listen(
      (v) {
        last = v;
        hub.add(v);
      },
      onError: (Object _) {}, // e.g. no native side in tests
    );
    return Stream<T>.multi((m) {
      final l = last;
      if (l != null) m.add(l);
      final sub = hub.stream.listen(m.add);
      m.onCancel = sub.cancel;
    }, isBroadcast: true);
  }
}
