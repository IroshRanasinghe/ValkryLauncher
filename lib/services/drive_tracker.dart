import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'native_bridge.dart';
import 'settings.dart';
import 'speed_limits.dart';

/// Speed, trip distance, drive time and heading from GPS.
/// Trip values reset every time the launcher starts (i.e. each car start).
class DriveTracker extends ChangeNotifier {
  DriveTracker._();

  static final instance = DriveTracker._();

  /// Measured speed. Trips, distance and "is it moving" checks use this.
  double speedKmh = 0;

  /// Speed for the dials and the speed alert: the GPS speed raised to match
  /// the car's own meter when that is set. The adapter's speed is the car's
  /// own already, so it is shown as it is.
  double get shownKmh =>
      speedFromObd ? speedKmh : speedKmh * AppSettings.instance.meterFactor;

  double tripKm = 0;

  /// Highest speed this trip.
  double maxSpeedKmh = 0;

  /// Height above sea level in metres (from GPS).
  double? altitude;
  Duration driveTime = Duration.zero;
  double? headingDeg;
  Position? lastPosition;
  bool permissionDenied = false;
  bool overLimit = false;

  /// Smoothed acceleration in km/h per second (negative when slowing).
  double accelKmhS = 0;
  DateTime? _lastFixAt;

  /// Set while an OBD adapter supplies the speed (more exact than GPS and
  /// works in tunnels).
  DateTime? _obdSpeedAt;
  bool get speedFromObd =>
      _obdSpeedAt != null &&
      DateTime.now().difference(_obdSpeedAt!) < const Duration(seconds: 3);

  StreamSubscription<Position>? _sub;
  Timer? _ticker;
  Position? _prev;

  /// Starts GPS. Only shows the permission prompt when [ask] is true
  /// (the setup wizard asks at the right moment instead of on first start).
  Future<void> start({bool ask = true}) async {
    if (_sub != null) return;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied && ask) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      permissionDenied = true;
      notifyListeners();
      return;
    }
    permissionDenied = false;

    _sub = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        intervalDuration: const Duration(seconds: 1),
      ),
    ).listen(_onPosition, onError: (_) {});

    // Count drive time only while actually moving.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (speedKmh >= 3) {
        driveTime += const Duration(seconds: 1);
        notifyListeners();
      }
    });
  }

  /// Speed reading from the OBD adapter.
  void setObdSpeed(double kmh) {
    _obdSpeedAt = DateTime.now();
    _setSpeed(kmh);
    _checkSpeedAlert();
    notifyListeners();
  }

  void _setSpeed(double newSpeed) {
    final now = DateTime.now();
    final last = _lastFixAt;
    if (last != null) {
      final dt = now.difference(last).inMilliseconds / 1000;
      if (dt > 0.2 && dt < 5) {
        final a = (newSpeed - speedKmh) / dt;
        accelKmhS = accelKmhS * 0.6 + a * 0.4; // light smoothing
      }
    }
    _lastFixAt = now;
    speedKmh = newSpeed;
    if (newSpeed > maxSpeedKmh) maxSpeedKmh = newSpeed;
  }

  /// Average moving speed this trip.
  double get avgSpeedKmh =>
      driveTime.inSeconds < 30 ? 0 : tripKm / (driveTime.inSeconds / 3600);

  void _onPosition(Position p) {
    final kmh = (p.speed.isNaN || p.speed < 0) ? 0.0 : p.speed * 3.6;
    // Ignore GPS jitter while parked; the OBD speed wins when present.
    if (!speedFromObd) _setSpeed(kmh < 1.5 ? 0.0 : kmh);
    if (p.heading >= 0 && speedKmh > 3) headingDeg = p.heading;

    final prev = _prev;
    if (prev != null && p.accuracy < 40 && speedKmh > 2) {
      final meters = Geolocator.distanceBetween(
        prev.latitude,
        prev.longitude,
        p.latitude,
        p.longitude,
      );
      if (meters < 200) {
        // Drop GPS jumps.
        tripKm += meters / 1000;
        AppSettings.instance.addOdometer(meters / 1000);
      }
    }
    _prev = p;
    lastPosition = p;
    if (p.altitude != 0) altitude = p.altitude;
    _checkSpeedAlert();
    notifyListeners();
  }

  /// The limit shown on the dial: the road's own limit from the map when
  /// known, otherwise the one chosen in settings (0 = none).
  int get activeLimit {
    if (AppSettings.instance.roadLimits) {
      final road = SpeedLimits.instance.current;
      if (road != null) return road;
    }
    return AppSettings.instance.speedLimit;
  }

  /// The limit comes from the map rather than settings.
  bool get limitFromRoad =>
      AppSettings.instance.roadLimits && SpeedLimits.instance.current != null;

  void _checkSpeedAlert() {
    final limit = activeLimit;
    if (limit <= 0) {
      overLimit = false;
      return;
    }
    final warnAt = limit + AppSettings.instance.limitMargin;
    if (!overLimit && shownKmh > warnAt) {
      overLimit = true;
      NativeBridge.beep();
    } else if (overLimit && shownKmh < warnAt - 3) {
      overLimit = false; // re-arm with a little hysteresis
    }
  }

  /// Clears trip distance and drive time (done on every car start).
  void resetTrip() {
    tripKm = 0;
    maxSpeedKmh = 0;
    driveTime = Duration.zero;
    _prev = null;
    notifyListeners();
  }

  String get headingLabel {
    final h = headingDeg;
    if (h == null) return '—';
    const names = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return names[((h + 22.5) % 360 ~/ 45)];
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }
}
