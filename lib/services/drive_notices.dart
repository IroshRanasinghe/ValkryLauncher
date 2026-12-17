import 'dart:async';

import 'package:flutter/material.dart';

import 'drive_tracker.dart';
import 'fuel_range.dart';
import 'headlights.dart';
import 'more_bridge.dart';
import 'native_bridge.dart';
import 'settings.dart';
import 'trip_log.dart';
import 'weather_service.dart';
import 'units.dart';

/// A short message shown at the top of the home screen.
class Notice {
  const Notice({
    required this.id,
    required this.icon,
    required this.title,
    this.text = '',
    this.color,
    this.action,
  });

  final String id;
  final IconData icon;
  final String title;
  final String text;
  final Color? color;
  final (String, VoidCallback)? action;
}

/// Break reminders, a headlights reminder at dusk, low fuel and the score
/// after each drive.
class DriveNotices extends ChangeNotifier {
  DriveNotices._();

  static final instance = DriveNotices._();

  Notice? current;
  Timer? _hide;

  DateTime? _drivingSince, _stoppedSince;
  String? _lightsShownOn;
  DateTime? _lightsOffAt;
  bool _lowFuelShown = false;

  void show(Notice n, {Duration duration = const Duration(seconds: 20)}) {
    current = n;
    notifyListeners();
    _hide?.cancel();
    _hide = Timer(duration, dismiss);
  }

  void dismiss() {
    _hide?.cancel();
    current = null;
    notifyListeners();
  }

  void start() {
    DriveTracker.instance.addListener(_tick);
    TripLog.instance.lastFinished.addListener(_onTripEnd);
  }

  void _tick() {
    final s = AppSettings.instance;
    final d = DriveTracker.instance;
    final now = DateTime.now();
    final moving = d.speedKmh >= 5;

    // Continuous driving; a stop of 10+ minutes counts as a break.
    if (moving) {
      _stoppedSince = null;
      _drivingSince ??= now;
    } else if (d.speedKmh < 2) {
      _stoppedSince ??= now;
      if (now.difference(_stoppedSince!) > const Duration(minutes: 10)) {
        _drivingSince = null;
      }
    }
    final since = _drivingSince;
    if (since != null && moving && s.breakHours > 0) {
      final driven = now.difference(since);
      if (driven >= Duration(minutes: (s.breakHours * 60).round())) {
        final h = driven.inMinutes ~/ 60, m = driven.inMinutes % 60;
        show(
          Notice(
            id: 'break',
            icon: Icons.local_cafe_rounded,
            title: 'Time for a break?',
            text:
                'You\'ve been driving ${h}h ${m.toString().padLeft(2, '0')}m. '
                'A short stop keeps you sharp.',
            color: const Color(0xFF2F7BFF),
          ),
          duration: const Duration(seconds: 30),
        );
        NativeBridge.beep().catchError((Object _) {});
        // Ask again in 30 minutes if there's still no stop.
        _drivingSince = now
            .subtract(Duration(minutes: (s.breakHours * 60).round()))
            .add(const Duration(minutes: 30));
      }
    }

    // Headlights at dusk. Once a day when the launcher can't tell whether
    // they're on; when it knows they're off, again every 15 minutes.
    final lights = Headlights.instance.on;
    final sunset = WeatherService.instance.sunset;
    final today = '${now.year}-${now.month}-${now.day}';
    final dusk = sunset != null
        ? now.isAfter(sunset.subtract(const Duration(minutes: 10)))
        : now.hour >= 18;
    if (s.lightsReminder &&
        moving &&
        d.speedKmh > 10 &&
        ((dusk && now.hour >= 12) ||
            (lights == false && WeatherService.instance.isNight)) &&
        (lights == null
            ? _lightsShownOn != today
            : !lights &&
                  (_lightsOffAt == null ||
                      now.difference(_lightsOffAt!) >=
                          const Duration(minutes: 15)))) {
      _lightsShownOn = today;
      _lightsOffAt = now;
      show(
        Notice(
          id: 'lights',
          icon: Icons.highlight_rounded,
          title: lights == false ? 'Headlights are off' : 'Headlights on?',
          text: 'It\'s getting dark. Lights help others see you.',
          color: const Color(0xFFFFB300),
        ),
      );
    }

    // Low fuel, once until the range goes back up.
    if (FuelRange.low) {
      if (!_lowFuelShown) {
        _lowFuelShown = true;
        showLowFuel();
      }
    } else {
      _lowFuelShown = false;
    }
  }

  void showLowFuel() {
    final r = FuelRange.rangeKm;
    final nav = AppSettings.instance.dockApp('nav');
    show(
      Notice(
        id: 'fuel',
        icon: Icons.local_gas_station_rounded,
        title: 'Low fuel',
        text: r == null
            ? 'Fill up soon.'
            : 'About ${Units.distance(r, digits: 0)} left in the tank.',
        color: Colors.orange,
        action: (
          'Find fuel',
          () => More.navigate(
            'fuel station',
            package: nav == null || nav.startsWith('builtin:') ? null : nav,
          ),
        ),
      ),
      duration: const Duration(seconds: 40),
    );
    NativeBridge.beep().catchError((Object _) {});
  }

  void _onTripEnd() {
    final t = TripLog.instance.lastFinished.value;
    if (t == null || t.score == null || !AppSettings.instance.driveScoreTips) {
      return;
    }
    if (t.km < 1) return;
    final sc = t.score!;
    show(
      Notice(
        id: 'score',
        icon: Icons.emoji_events_rounded,
        title: 'Drive score $sc  ·  ${Units.distance(t.km)}',
        text: driveTip(t),
        color: scoreColor(sc),
      ),
      duration: const Duration(seconds: 25),
    );
  }

  /// Simulation / testing aid: reset the counters.
  @visibleForTesting
  void reset() {
    _drivingSince = null;
    _stoppedSince = null;
    _lightsShownOn = null;
    _lightsOffAt = null;
    _lowFuelShown = false;
    current = null;
  }
}

Color scoreColor(int score) => score >= 85
    ? const Color(0xFF2ECC71)
    : score >= 65
    ? const Color(0xFFFFB300)
    : const Color(0xFFE53935);
