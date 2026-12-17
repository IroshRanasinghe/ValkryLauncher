import 'dart:async';

import 'package:flutter/foundation.dart';

import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'settings.dart';

/// Works out when the car is reversing and which way it is turning, from
/// the head unit's motion sensors plus GPS / OBD speed.
///
/// There is no reverse-gear signal on a basic OBD dongle, so reversing is
/// guessed: the car is stopped, then starts moving while the sensors feel
/// a push towards the back. Which screen axis points forward differs per
/// unit, so it is learnt from normal driving first ([learnt]).
class ReverseWatch extends ChangeNotifier {
  ReverseWatch._();

  static final instance = ReverseWatch._();

  /// The car is (probably) reversing.
  bool reversing = false;

  /// Turn rate about the vertical axis in rad/s, positive = turning left
  /// (counter-clockwise seen from above).
  double yawRate = 0;

  /// The unit reported a gyroscope.
  bool hasGyro = false;

  /// The unit reported an accelerometer.
  bool hasAccel = false;

  /// Steering curvature in 1/m, positive = wheels turned left. Smoothed.
  double curvature = 0;

  StreamSubscription<Map<String, dynamic>>? _sub;
  double _fwd = 0; // smoothed forward acceleration, g
  DateTime? _stoppedSince, _pushBackSince, _pushFwdSince, _parkedSince;
  double _learnSum = 0;
  int _learnN = 0;

  bool get learnt => AppSettings.instance.forwardAxisSign != 0;

  /// Reversing can be detected on this unit.
  bool get canDetect => hasAccel && learnt;

  final _holders = <Object>{};

  /// Keeps the sensors running until [who] calls [release].
  void hold(Object who) {
    _holders.add(who);
    _sub ??= Extra.sensors().listen(_onSensors, onError: (Object _) {});
  }

  /// The sensors stop once nobody needs them.
  void release(Object who) {
    if (!_holders.remove(who) || _holders.isNotEmpty) return;
    _sub?.cancel();
    _sub = null;
    // Nothing would end these without readings.
    _set(false);
    _fwd = yawRate = curvature = 0;
    _stoppedSince = null;
  }

  /// Feed one sensor sample (also used by tests).
  @visibleForTesting
  void feed(
    Map<String, dynamic> e, {
    required double speedKmh,
    double accelKmhS = 0,
    DateTime? now,
  }) {
    _onSample(
      e,
      speedKmh: speedKmh,
      accelKmhS: accelKmhS,
      now: now ?? DateTime.now(),
    );
  }

  void _onSensors(Map<String, dynamic> e) {
    final d = DriveTracker.instance;
    _onSample(
      e,
      speedKmh: d.speedKmh,
      accelKmhS: d.accelKmhS,
      now: DateTime.now(),
    );
  }

  void _onSample(
    Map<String, dynamic> e, {
    required double speedKmh,
    required double accelKmhS,
    required DateTime now,
  }) {
    if (e['hasGyro'] is bool) hasGyro = e['hasGyro'] as bool;
    if (e['hasAccel'] is bool) hasAccel = e['hasAccel'] as bool;
    if (e['yaw'] is num) {
      hasGyro = true;
      yawRate = (e['yaw'] as num).toDouble();
    }
    final s = AppSettings.instance;
    final gy = e['gy'];
    if (gy is num) {
      hasAccel = true;
      final raw = gy.toDouble();
      // Learn which way is forward: hard acceleration while driving on.
      if (!learnt && speedKmh > 12 && accelKmhS.abs() > 3) {
        _learnSum += raw * accelKmhS.sign;
        _learnN++;
        if (_learnN >= 25 && _learnSum.abs() > 0.4) {
          s.forwardAxisSign = _learnSum > 0 ? 1 : -1;
        }
      }
      final sign = s.forwardAxisSign;
      _fwd = 0.7 * _fwd + 0.3 * raw * (sign == 0 ? 0 : sign);
    }

    // Steering curvature from turn rate and speed.
    final v = speedKmh / 3.6;
    if (v > 0.4) {
      final k = (reversing ? -yawRate : yawRate) / v;
      curvature = 0.8 * curvature + 0.2 * k.clamp(-0.25, 0.25);
    } else if (v < 0.1) {
      curvature *= 0.95;
    }

    _detect(speedKmh, now);
    notifyListeners();
  }

  void _detect(double speedKmh, DateTime now) {
    if (!canDetect) return;
    if (speedKmh < 1.5) {
      _stoppedSince ??= now;
    } else {
      _stoppedSince = null;
    }
    if (!reversing) {
      final stopped =
          _stoppedSince != null &&
          now.difference(_stoppedSince!) > const Duration(milliseconds: 900);
      final slow = speedKmh < 4;
      if ((stopped || slow) && _fwd < -0.05) {
        _pushBackSince ??= now;
        if (now.difference(_pushBackSince!) >
            const Duration(milliseconds: 600)) {
          _set(true);
        }
      } else {
        _pushBackSince = null;
      }
      return;
    }
    // Reversing: ends when the car pulls forward, speeds up, or parks.
    if (speedKmh > 15) return _set(false);
    if (_fwd > 0.07 && speedKmh < 6) {
      _pushFwdSince ??= now;
      if (now.difference(_pushFwdSince!) > const Duration(milliseconds: 600)) {
        _set(false);
      }
    } else {
      _pushFwdSince = null;
    }
    if (speedKmh < 0.5) {
      _parkedSince ??= now;
      if (now.difference(_parkedSince!) > const Duration(seconds: 25)) {
        _set(false);
      }
    } else {
      _parkedSince = null;
    }
  }

  void _set(bool r) {
    reversing = r;
    _pushBackSince = _pushFwdSince = _parkedSince = null;
  }

  /// Forget what was learnt (Settings → Reverse camera → Relearn).
  void relearn() {
    AppSettings.instance.forwardAxisSign = 0;
    _learnSum = 0;
    _learnN = 0;
    _set(false);
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    reversing = false;
    curvature = 0;
    yawRate = 0;
    _fwd = 0;
    _stoppedSince = null;
    _learnSum = 0;
    _learnN = 0;
    _set(false);
  }
}

/// Which way the guide lines bend, for the label: -1 right, 0 straight,
/// 1 left.
int turnSide(double curvature) =>
    curvature > 0.02 ? 1 : (curvature < -0.02 ? -1 : 0);

/// Beep interval for the reversing speed (faster when moving faster);
/// null = no beeps (stopped).
Duration? beepInterval(double speedKmh) {
  if (speedKmh < 0.8) return null;
  final ms = (1300 - speedKmh * 160).clamp(220, 1300).round();
  return Duration(milliseconds: ms);
}
