import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'app_nav.dart';
import 'app_update.dart';
import 'drive_tracker.dart';
import 'licence.dart';
import 'remote_catalog.dart';
import 'settings.dart';

/// Keeps a JSON tree in step with a Firebase Realtime Database address, using
/// the database's plain web stream (server-sent events). No Google Play
/// services needed, which many head units don't have.
class RemoteStream {
  RemoteStream(this.url, this.onValue, {http.Client Function()? client})
    : _newClient = client ?? http.Client.new;

  final Uri url;

  /// The whole value each time any of it changes (null = nothing there).
  final void Function(Object? value) onValue;
  final http.Client Function() _newClient;

  final connected = ValueNotifier(false);

  /// The database sends a keep-alive every 30 seconds. Longer silence means
  /// the connection is gone, e.g. the unit slept or left its hotspot.
  static const silence = Duration(seconds: 75);
  static const _firstWait = Duration(seconds: 2),
      _maxWait = Duration(minutes: 1);

  http.Client? _client;
  StreamSubscription<String>? _lines;
  Timer? _watchdog, _retry;
  Duration _wait = _firstWait;
  Object? _tree;
  String _event = '';
  bool _stopped = true;

  void start() {
    if (!_stopped) return;
    _stopped = false;
    _connect();
  }

  void stop() {
    _stopped = true;
    _close();
  }

  void _close() {
    _watchdog?.cancel();
    _retry?.cancel();
    _lines?.cancel();
    _client?.close();
    _client = null;
    connected.value = false;
  }

  Future<void> _connect() async {
    final client = _client = _newClient();
    _alive();
    try {
      final r = await client.send(
        http.Request('GET', url)..headers['Accept'] = 'text/event-stream',
      );
      if (_client != client) return; // Closed while waiting.
      if (r.statusCode != 200) return _again();
      _lines = r.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _onLine,
            onError: (Object _) => _again(),
            onDone: _again,
            cancelOnError: true,
          );
    } catch (_) {
      if (_client == client) _again(); // No internet right now.
    }
  }

  void _alive() {
    _watchdog?.cancel();
    _watchdog = Timer(silence, _again);
  }

  void _again() {
    _close();
    if (_stopped) return;
    _retry = Timer(_wait, _connect);
    _wait = _wait * 2 > _maxWait ? _maxWait : _wait * 2;
  }

  void _onLine(String line) {
    _alive();
    if (line.startsWith('event:')) {
      _event = line.substring(6).trim();
      if (_event == 'cancel' || _event == 'auth_revoked') _again();
      return;
    }
    if (!line.startsWith('data:') || (_event != 'put' && _event != 'patch')) {
      return;
    }
    try {
      final m = jsonDecode(line.substring(5)) as Map;
      final path = [
        for (final p in (m['path'] as String).split('/'))
          if (p.isNotEmpty) p,
      ];
      if (_event == 'put') {
        _tree = putAt(_tree, path, m['data']);
      } else {
        for (final e in (m['data'] as Map).entries) {
          _tree = putAt(_tree, [
            ...path,
            for (final p in '${e.key}'.split('/'))
              if (p.isNotEmpty) p,
          ], e.value);
        }
      }
    } catch (_) {
      return _again(); // Out of step: a new connection starts afresh.
    }
    _wait = _firstWait;
    connected.value = true;
    onValue(_tree);
  }

  /// [tree] with [value] at [path]. Null removes, as in the database.
  @visibleForTesting
  static Object? putAt(Object? tree, List<String> path, Object? value) {
    if (path.isEmpty) return value;
    final m = <String, Object?>{
      if (tree is Map)
        for (final e in tree.entries) '${e.key}': e.value,
      if (tree is List)
        for (var i = 0; i < tree.length; i++)
          if (tree[i] != null) '$i': tree[i],
    };
    final child = putAt(m[path.first], path.sublist(1), value);
    child == null ? m.remove(path.first) : m[path.first] = child;
    return m.isEmpty ? null : m;
  }
}

/// What the website says about one setting.
class RemoteValue {
  const RemoteValue(this.value, {required this.locked, required this.sentAt});

  final Object value;

  /// The driver can't change it.
  final bool locked;

  /// When the administrator set it.
  final int sentAt;

  /// The known settings in [tree], a `config/…` part of the database.
  /// Anything this version doesn't know is left out, so a newer website can't
  /// upset an older launcher.
  static Map<String, RemoteValue> parse(Object? tree) {
    final settings = tree is Map ? tree['settings'] : null;
    if (settings is! Map) return {};
    final out = <String, RemoteValue>{};
    for (final e in settings.entries) {
      final m = e.value;
      if (m is! Map) continue;
      final raw = m['v'];
      final Object? value;
      if (e.key == offeredLayoutsKey) {
        final names = raw is List
            ? raw
            : raw is Map
            ? raw.values
            : const [];
        final known = [
          for (final l in HomeLayout.available)
            if (names.contains(l.name)) l.name,
        ];
        value = known.isEmpty ? null : known;
      } else {
        value = remoteSettings[e.key]?.accept(raw);
      }
      if (value == null) continue;
      final at = m['at'];
      out['${e.key}'] = RemoteValue(
        value,
        locked: m['lock'] == true,
        sentAt: at is num ? at.toInt() : 0,
      );
    }
    return out;
  }
}

/// Settings sent from the admin website (the `admin` folder): some for all
/// cars, some for this one. This car's own win.
///
/// A locked setting holds until the website lets go of it. Any other is set
/// once and is then the driver's to change.
class RemoteConfig extends ChangeNotifier {
  RemoteConfig._();

  static RemoteConfig instance = RemoteConfig._();

  @visibleForTesting
  factory RemoteConfig.forTest({
    String url = '',
    http.Client Function()? client,
    Duration parkedFor = Duration.zero,
  }) => RemoteConfig._()
    .._url = url
    .._client = client
    .._parkedFor = parkedFor;

  /// The database's address, from tool/release.conf. Empty = switched off.
  static const _builtInUrl = String.fromEnvironment('REMOTE_CONFIG_URL');

  String _url = _builtInUrl;
  http.Client Function()? _client;

  /// Nothing on screen changes while driving, nor at a red light.
  Duration _parkedFor = const Duration(minutes: 2);

  bool get enabled => _url.isNotEmpty;

  String unitCode = '';
  Object? _all, _mine;
  RemoteStream? _allStream, _mineStream;
  Timer? _parkedTimer, _statusTimer;
  bool _waiting = false, _reporting = false, _reportAgain = false;

  /// Runs since the car last moved; stopped = it hasn't moved yet.
  final _sinceMoving = Stopwatch();

  bool get connected =>
      (_allStream?.connected.value ?? false) &&
      (_mineStream?.connected.value ?? false);

  /// Changes have arrived and wait for the car to be parked.
  bool get waiting => _waiting;

  bool get parked =>
      !_sinceMoving.isRunning || _sinceMoving.elapsed >= _parkedFor;

  // Keeps a "?ns=…" on the address, which the local test database needs.
  Uri _at(String path) => Uri.parse(_url).replace(path: '/$path.json');

  /// Before runApp(), so locks hold without internet and from the first frame.
  Future<void> load() async {
    if (!enabled) return;
    final s = AppSettings.instance;
    try {
      final m = jsonDecode(s.remoteCache) as Map;
      _all = m['all'];
      _mine = m['mine'];
    } catch (_) {} // Nothing saved yet.
    await _apply();
  }

  Future<void> start() async {
    if (!enabled || _allStream != null) return;
    DriveTracker.instance.addListener(_onDrive);
    _allStream = RemoteStream(_at('config/global'), (v) {
      _all = v;
      _received();
    }, client: _client);
    _allStream!
      ..connected.addListener(_onConnection)
      ..start();
    unitCode = await Licence.instance.readUnitCode();
    if (_allStream == null) return; // Stopped meanwhile.
    _mineStream = RemoteStream(_at('config/units/$unitCode'), (v) {
      _mine = v;
      _received();
    }, client: _client);
    _mineStream!
      ..connected.addListener(_onConnection)
      ..start();
    _statusTimer = Timer.periodic(const Duration(minutes: 5), (_) => report());
  }

  void stop() {
    DriveTracker.instance.removeListener(_onDrive);
    _allStream?.stop();
    _mineStream?.stop();
    _allStream = _mineStream = null;
    _parkedTimer?.cancel();
    _statusTimer?.cancel();
  }

  void _onConnection() {
    notifyListeners();
    if (connected) report();
  }

  void _onDrive() {
    if (DriveTracker.instance.speedKmh < 3) return;
    _sinceMoving
      ..reset()
      ..start();
  }

  void _received() {
    // Saved first: if the unit loses power now, it starts up with the change.
    AppSettings.instance.remoteCache = jsonEncode({'all': _all, 'mine': _mine});
    _applyWhenParked();
  }

  void _applyWhenParked() {
    _parkedTimer?.cancel();
    if (parked) {
      _waiting = false;
      _apply().then((_) => report());
    } else {
      _waiting = true;
      _parkedTimer = Timer(const Duration(seconds: 5), _applyWhenParked);
    }
    notifyListeners();
  }

  Future<void> _apply() {
    _revAll = _rev(_all);
    _revMine = _rev(_mine);
    return AppSettings.instance.applyRemote({
      ...RemoteValue.parse(_all),
      ...RemoteValue.parse(_mine),
    });
  }

  /// The versions in use, which can be behind what has arrived.
  int _revAll = 0, _revMine = 0;

  static int _rev(Object? tree) {
    final r = tree is Map ? tree['rev'] : null;
    return r is num ? r.toInt() : 0;
  }

  /// Tells the website which settings this car has. The database only takes
  /// it from cars an administrator has added; for any other car it is refused
  /// and nothing is stored.
  Future<void> report() async {
    if (!connected) return;
    if (_reporting) {
      _reportAgain = true;
      return;
    }
    _reporting = true;
    final client = (_client ?? http.Client.new)();
    try {
      InstalledApp? app;
      try {
        app = await AppUpdate.installed();
      } catch (_) {} // Not on Android.
      await client
          .put(
            _at('status/$unitCode'),
            body: jsonEncode({
              'version': app?.versionName ?? '',
              'layout': AppSettings.instance.layout.name,
              'revAll': _revAll,
              'revMine': _revMine,
              'seen': {'.sv': 'timestamp'},
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      // Sent again in five minutes.
    } finally {
      client.close();
      _reporting = false;
    }
    if (_reportAgain) {
      _reportAgain = false;
      await report();
    }
  }

  static DateTime? _told;

  /// A short note when the driver tries to change a locked setting.
  static void tellLocked(String key) {
    final now = DateTime.now();
    // A slider asks many times a second.
    if (_told != null && now.difference(_told!) < const Duration(seconds: 3)) {
      return;
    }
    final context = appNavigator.currentContext;
    if (context == null) return;
    _told = now;
    final name = remoteSettings[key]?.label ?? 'This setting';
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('$name is set by your administrator')),
    );
  }
}
