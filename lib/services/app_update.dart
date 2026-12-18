import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../screens/settings_screen.dart';
import 'app_nav.dart';
import 'drive_notices.dart';
import 'drive_tracker.dart';
import 'settings.dart';

/// This launcher as installed.
class InstalledApp {
  const InstalledApp({
    required this.versionName,
    required this.build,
    required this.abis,
    required this.canInstall,
    required this.folder,
  });

  final String versionName;

  /// The build number from pubspec (`1.0.0+3` → 3). APKs split per CPU add
  /// 1000 or 2000 to Android's version code, so that part is dropped.
  final int build;

  /// CPU types this unit runs, best first (e.g. arm64-v8a, armeabi-v7a).
  final List<String> abis;

  /// Android lets the launcher install apps ("Install unknown apps").
  final bool canInstall;

  /// Where downloads go.
  final String folder;

  String get label => '$versionName (build $build)';
}

/// A version offered by the update link.
class AvailableUpdate {
  const AvailableUpdate({
    required this.versionName,
    required this.build,
    required this.apkUrl,
    this.notes = '',
  });

  final String versionName;
  final int build;
  final Uri apkUrl;
  final String notes;

  /// Reads update.json (written by `tool/release.sh`):
  ///
  ///     {"versionName": "1.0.1", "build": 2, "notes": "…",
  ///      "apks": {"arm64-v8a": "car_launcher-1.0.1-arm64.apk",
  ///               "armeabi-v7a": "…-arm32.apk", "universal": "…"}}
  ///
  /// APK names may be full links or names next to update.json. Picks the
  /// APK for the first of [abis] it has, else the universal one.
  static AvailableUpdate? parse(String body, Uri from, List<String> abis) {
    final j = jsonDecode(body);
    if (j is! Map) return null;
    final apks = j['apks'];
    String? apk;
    if (apks is Map) {
      for (final a in [...abis, 'universal']) {
        if (apks[a] is String) {
          apk = apks[a] as String;
          break;
        }
      }
    } else if (j['apk'] is String) {
      apk = j['apk'] as String;
    }
    final build = j['build'];
    if (apk == null || build is! int) return null;
    return AvailableUpdate(
      versionName: '${j['versionName'] ?? build}',
      build: build,
      apkUrl: from.resolve(apk),
      notes: '${j['notes'] ?? ''}',
    );
  }
}

/// What's inside an APK file.
class ApkFile {
  const ApkFile(this.path, this.packageName, this.versionName, this.build);
  final String path;
  final String packageName;
  final String versionName;
  final int build;
}

/// Checking for, downloading and installing new versions of the launcher.
class AppUpdate {
  AppUpdate._();

  static const _ch = MethodChannel('car_launcher/update');
  static const packageName = 'lk.codezync.car_launcher';

  static final _installDone = StreamController<(bool, String?)>.broadcast();

  /// Android's answer after an install (true = installed). On success the
  /// launcher restarts, so this mostly reports failures and cancels.
  static Stream<(bool, String?)> get installResults => _installDone.stream;

  static bool _listening = false;
  static void _listen() {
    if (_listening) return;
    _listening = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'installStatus') {
        final m = call.arguments as Map;
        _installDone.add((m['ok'] == true, m['message'] as String?));
      }
    });
  }

  static Future<InstalledApp> installed() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('info') ?? {};
    return InstalledApp(
      versionName: '${m['versionName'] ?? ''}',
      build: ((m['versionCode'] as num?)?.toInt() ?? 0) % 1000,
      abis: [for (final a in (m['abis'] as List? ?? const [])) '$a'],
      canInstall: m['canInstall'] == true,
      folder: '${m['folder'] ?? Directory.systemTemp.path}',
    );
  }

  /// The newer version at [link], or null when this one is up to date.
  /// Throws when the link can't be read.
  static Future<AvailableUpdate?> check(
    String link, {
    InstalledApp? app,
    http.Client? client,
  }) async {
    app ??= await installed();
    final url = Uri.parse(link.trim());
    final c = client ?? http.Client();
    try {
      final r = await c.get(url).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) {
        throw HttpException('The update link answered ${r.statusCode}');
      }
      final u = AvailableUpdate.parse(r.body, url, app.abis);
      if (u == null) throw const FormatException('Not an update file');
      return u.build > app.build ? u : null;
    } finally {
      if (client == null) c.close();
    }
  }

  /// Downloads [u]'s APK, reporting progress 0–1 (null while the size is
  /// unknown). Returns the file's path.
  static Future<String> download(
    AvailableUpdate u,
    void Function(double?) onProgress, {
    InstalledApp? app,
  }) async {
    app ??= await installed();
    final file = File('${app.folder}/update.apk');
    final c = http.Client();
    try {
      final r = await c.send(http.Request('GET', u.apkUrl));
      if (r.statusCode != 200) {
        throw HttpException('The download answered ${r.statusCode}');
      }
      final total = r.contentLength;
      var got = 0;
      final sink = file.openWrite();
      await for (final chunk in r.stream) {
        sink.add(chunk);
        got += chunk.length;
        onProgress(total == null || total == 0 ? null : got / total);
      }
      await sink.close();
      return file.path;
    } finally {
      c.close();
    }
  }

  /// Lets you pick an APK (USB drive, Downloads…). Null if cancelled.
  static Future<String?> pickApk() => _ch.invokeMethod<String>('pickApk');

  /// What's in the APK at [path], or null if it isn't an app.
  static Future<ApkFile?> read(String path) async {
    final m = await _ch.invokeMapMethod<String, dynamic>('apkInfo', {
      'path': path,
    });
    if (m == null) return null;
    return ApkFile(
      path,
      '${m['packageName']}',
      '${m['versionName']}',
      ((m['versionCode'] as num?)?.toInt() ?? 0) % 1000,
    );
  }

  /// Opens Android's "Install unknown apps" switch if it's off. True when
  /// installing is allowed.
  static Future<bool> allowInstalls() async =>
      await _ch.invokeMethod<bool>('allowInstalls') ?? false;

  /// Hands the APK to Android, which asks you to confirm.
  static Future<void> install(String path) async {
    _listen();
    await _ch.invokeMethod('install', {'path': path});
  }

  static Future<void> deleteFile(String path) =>
      _ch.invokeMethod('deleteFile', {'path': path});
}

/// Looks for a new version about once a day and, while parked, puts an
/// "Update ready" notice on the home screen.
class UpdateWatch {
  UpdateWatch._();

  /// The newer version found, if any.
  static final available = ValueNotifier<AvailableUpdate?>(null);

  static Timer? _timer;

  /// Set by the home screen's update pill: Settings → App starts the
  /// download as soon as it opens.
  static bool installRequested = false;

  /// Opens Settings → App and starts updating to [available].
  static void openInstall() {
    installRequested = true;
    appNavigator.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsScreen(section: SettingsSection.app),
      ),
    );
  }

  static void start() {
    _timer?.cancel();
    // First look a minute after start-up, then every hour (a check only
    // runs when the last one was 20+ hours ago).
    _timer = Timer(const Duration(minutes: 1), () {
      _tick();
      _timer = Timer.periodic(const Duration(hours: 1), (_) => _tick());
    });
  }

  static Future<void> _tick() async {
    final s = AppSettings.instance;
    final found = available.value;
    if (found != null) {
      _announce(found);
      return;
    }
    if (!s.autoUpdateCheck || s.updateUrl.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - s.lastUpdateCheck < const Duration(hours: 20).inMilliseconds) {
      return;
    }
    try {
      final u = await AppUpdate.check(s.updateUrl);
      // While an update waits, look again after each restart so the home
      // screen's pill comes back after the car is switched off and on.
      if (u == null) s.lastUpdateCheck = now;
      available.value = u;
      if (u != null) _announce(u);
    } catch (_) {
      // No internet right now: try again next hour.
    }
  }

  static bool _shown = false;

  static void _announce(AvailableUpdate u) {
    final s = AppSettings.instance;
    if (_shown || u.build <= s.skippedUpdateBuild) return;
    if (DriveTracker.instance.speedKmh >= 3) return; // wait until parked
    _shown = true;
    s.skippedUpdateBuild = u.build; // announce each version once
    DriveNotices.instance.show(
      Notice(
        id: 'update',
        icon: Icons.system_update_rounded,
        title: 'Update ready: version ${u.versionName}',
        text: 'Install it from Settings → App when you\'re parked',
        action: ('Update', openInstall),
      ),
      duration: const Duration(minutes: 1),
    );
  }
}
