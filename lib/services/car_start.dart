import 'dart:async';

import '../screens/start_splash.dart';

import 'car_link.dart';
import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'native_bridge.dart';
import 'settings.dart';
import 'trip_log.dart';

/// What happens when the car is started: reset the trip and run the chosen
/// start action (resume music, open navigation or play radio).
class CarStart {
  CarStart._();

  static Future<void> init() async {
    NativeBridge.onCarStart(run);
    if (await NativeBridge.consumeCarStart()) run();
  }

  static Future<void> run() async {
    final s = AppSettings.instance;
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
    switch (s.startAction) {
      case StartAction.none:
        break;
      case StartAction.music:
        if (!await NativeBridge.mediaCommand('play')) {
          // No music session yet: open the music app, then press play.
          final pkg = s.dockApp('music');
          if (pkg != null && await NativeBridge.launch(pkg)) {
            await Future<void>.delayed(const Duration(seconds: 3));
            await NativeBridge.mediaCommand('play');
          }
        }
      case StartAction.nav:
        _open(s.dockApp('nav'));
      case StartAction.radio:
        _open(s.dockApp('radio'));
    }
  }

  static void _open(String? pkg) {
    if (pkg != null) NativeBridge.launch(pkg);
  }
}
