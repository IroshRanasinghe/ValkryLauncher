import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'headlights.dart';
import 'native_bridge.dart';
import 'settings.dart';

enum SetupStep { home, location, music, car, headlights }

/// Which first-run steps are done. Re-checked whenever the app comes back to
/// the front, because most steps are finished in Android's own settings.
class SetupStatus extends ChangeNotifier {
  SetupStatus._();

  static final instance = SetupStatus._();

  final Map<SetupStep, bool> _done = {
    for (final s in SetupStep.values) s: false,
  };
  bool gpsOff = false;
  bool locationBlocked = false;

  bool isDone(SetupStep s) => _done[s]!;

  /// Skipped by the driver, and still not done.
  bool isSkipped(SetupStep s) =>
      !_done[s]! && AppSettings.instance.setupSkipped.contains(s.name);

  void skip(SetupStep s) {
    final a = AppSettings.instance;
    a.setupSkipped = {...a.setupSkipped, s.name};
    notifyListeners();
  }

  /// The launcher can tell when the headlights are on.
  bool get lightsKnown =>
      AppSettings.instance.lightSignal != null ||
      Headlights.instance.on != null;

  int get remaining => _done.values.where((d) => !d).length;
  bool get allDone => remaining == 0;

  SetupStep? get firstOpen =>
      SetupStep.values.where((s) => !_done[s]!).firstOrNull;

  Future<void> refresh() async {
    final perm = await Geolocator.checkPermission();
    final gpsOn = await Geolocator.isLocationServiceEnabled();
    final granted =
        perm == LocationPermission.always ||
        perm == LocationPermission.whileInUse;
    gpsOff = !gpsOn;
    locationBlocked = perm == LocationPermission.deniedForever;
    _done[SetupStep.home] = await NativeBridge.isDefaultHome();
    _done[SetupStep.location] = granted && gpsOn;
    _done[SetupStep.music] = await NativeBridge.hasNotificationAccess();
    _done[SetupStep.car] = AppSettings.instance.setupCarDone;
    // Learnt, already known from the car link, or looked for without luck.
    _done[SetupStep.headlights] =
        lightsKnown || AppSettings.instance.setupNoLightSignal;
    notifyListeners();
  }
}
