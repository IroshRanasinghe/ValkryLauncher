import 'dart:async';

import 'package:flutter/foundation.dart';

import '../screens/start_splash.dart';

import 'app_update.dart';
import 'car_link.dart';
import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'licence.dart';
import 'native_bridge.dart';
import 'radio_service.dart';
import 'settings.dart';
import 'trip_log.dart';
import 'welcome_voice.dart';

/// What happens when the car is started: reset the trip and run the chosen
/// start action (resume music, open navigation or play radio).
class CarStart {
  CarStart._();

  static StreamSubscription<NowPlaying>? _playing;

  static Future<void> init() async {
    _playing ??= NativeBridge.nowPlaying.listen(onNowPlaying, onError: (_) {});
    NativeBridge.onCarStart(check);
    await check(opened: true);
  }

  /// Asks the unit whether the car was started. [opened]: the launcher has
  /// just been opened, which always shows the welcome screen.
  @visibleForTesting
  static Future<void> check({bool opened = false}) async {
    switch (await NativeBridge.consumeCarStart()) {
      case 'start':
        unawaited(run());
      case 'wake':
        // A short stop: the trip goes on, so only the welcome screen.
        unawaited(StartSplash.show());
      default:
        if (opened) unawaited(StartSplash.show());
    }
  }

  static Future<void> run() async {
    final s = AppSettings.instance;
    unawaited(Licence.instance.carStarted());
    // Welcome screen first, while the unit finishes waking up.
    unawaited(StartSplash.show());
    // Close the previous drive before counters start again.
    TripLog.instance.finish();
    if (s.resetTripOnStart) {
      DriveTracker.instance.resetTrip();
      CarLink.instance.resetTrip();
    }
    // Give the head unit a moment to finish waking (Bluetooth, audio).
    await Future<void>.delayed(const Duration(seconds: 4));
    // On the home screen: the chime and the spoken welcome, once the
    // welcome screen has gone. Music and the start apps wait for it, so
    // they don't talk over each other.
    await StartSplash.closed;
    await WelcomeVoice.play();
    // Extra apps first (dashcam, OBD app...), a few seconds apart.
    if (s.startApps.isNotEmpty) {
      for (final pkg in s.startApps) {
        await NativeBridge.launch(pkg);
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (s.startReturnHome) {
        await Extra.bringToFront();
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    // Then each step that is switched on: the sound, navigation, and back
    // to the launcher.
    var away = false;
    if (s.startMusic) {
      await resumeMusic();
      away = true;
    } else if (s.startRadio) {
      away = !await playRadio();
    }
    if (s.startNav) {
      if (away) await Future<void>.delayed(const Duration(seconds: 2));
      _open(s.dockApp('nav'));
      away = true;
    }
    if (s.startEndHome && away) {
      await Future<void>.delayed(const Duration(seconds: 4));
      await Extra.bringToFront();
    }
  }

  /// Plays the radio: the last internet radio station, right here, or the
  /// radio app when the dock's radio is another app. False when an app was
  /// opened.
  static Future<bool> playRadio() async {
    final pkg = AppSettings.instance.dockApp('radio');
    final station = RadioService.lastStation;
    if ((pkg == null || pkg == 'builtin:radio') && station != null) {
      await RadioService.play(station);
      return true;
    }
    _open(pkg);
    return pkg == null || pkg.startsWith('builtin:');
  }

  /// Remembers which app plays music.
  @visibleForTesting
  static void onNowPlaying(NowPlaying np) {
    final pkg = np.package, s = AppSettings.instance;
    if (np.playing && pkg != null && pkg != s.lastPlayer) s.lastPlayer = pkg;
  }

  /// Carries on with the music from the last drive. False when there was
  /// nothing to carry on with and no music app to open.
  static Future<bool> resumeMusic() async {
    final s = AppSettings.instance;
    final pkg = s.dockApp('music');
    final own = pkg == 'builtin:music';
    // The launcher's own player comes first when it played last: another
    // app's session (often Bluetooth's) may already be there but silent.
    final last = s.lastPlayer;
    final ownLast = last == AppUpdate.packageName || (last == null && own);
    if (ownLast && await Extra.resumePlayer()) return true;
    if (await NativeBridge.mediaCommand('play')) return true;
    if (own && !ownLast && await Extra.resumePlayer()) return true;
    // No music session yet: open the music app, then press play.
    if (pkg != null && await NativeBridge.launch(pkg)) {
      await Future<void>.delayed(const Duration(seconds: 3));
      await NativeBridge.mediaCommand('play');
      return true;
    }
    return false;
  }

  static void _open(String? pkg) {
    if (pkg != null) NativeBridge.launch(pkg);
  }
}
