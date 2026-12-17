import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'drive_tracker.dart';
import 'place_names.dart';

/// Current weather from Open-Meteo (free, no API key).
class WeatherService extends ChangeNotifier {
  WeatherService._();

  static final instance = WeatherService._();

  double? temp;
  double? high;
  double? low;
  int? code;
  DateTime? sunrise;
  DateTime? sunset;

  /// The weather hour by hour, from the hour of the last update on.
  List<HourWeather> hours = const [];

  /// The area the weather is for, such as "Nugegoda", once it is known.
  String? place;
  Position? _at;
  DateTime? _fetchedAt, _triedAt;
  bool _loading = false;
  Timer? _timer;

  void start() {
    if (_timer != null) return;
    DriveTracker.instance.addListener(locationChanged);
    PlaceNames.instance.addListener(_findPlace);
    _timer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _fetch(force: true),
    );
  }

  @visibleForTesting
  void locationChanged({DateTime? now}) {
    if (_fetchedAt == null) {
      _fetch();
      return;
    }
    if (place == null) _findPlace();
    // A long drive: the weather and the name of the new area.
    final at = _at, pos = DriveTracker.instance.lastPosition;
    final tried = _triedAt;
    if (at == null || pos == null) return;
    if (tried != null &&
        (now ?? DateTime.now()).difference(tried) <
            const Duration(minutes: 1)) {
      return;
    }
    if (Geolocator.distanceBetween(
          at.latitude,
          at.longitude,
          pos.latitude,
          pos.longitude,
        ) >
        10000) {
      _fetch(force: true);
    }
  }

  void _findPlace() {
    final name = PlaceNames.instance.of(_at?.latitude, _at?.longitude);
    if (name == null || name == place) return;
    place = name;
    notifyListeners();
  }

  Future<void> _fetch({bool force = false}) async {
    final pos = DriveTracker.instance.lastPosition;
    if (pos == null || _loading) return;
    if (!force && _fetchedAt != null) return;
    _loading = true;
    _triedAt = DateTime.now();
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': pos.latitude.toStringAsFixed(3),
        'longitude': pos.longitude.toStringAsFixed(3),
        'current': 'temperature_2m,weather_code',
        'hourly': 'temperature_2m,weather_code',
        'forecast_hours': '12',
        'daily': 'temperature_2m_max,temperature_2m_min,sunrise,sunset',
        'timezone': 'auto',
        'forecast_days': '1',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        final cur = j['current'] as Map<String, dynamic>;
        final daily = j['daily'] as Map<String, dynamic>;
        temp = (cur['temperature_2m'] as num).toDouble();
        code = (cur['weather_code'] as num).toInt();
        high = ((daily['temperature_2m_max'] as List).first as num).toDouble();
        low = ((daily['temperature_2m_min'] as List).first as num).toDouble();
        sunrise = DateTime.tryParse((daily['sunrise'] as List).first as String);
        sunset = DateTime.tryParse((daily['sunset'] as List).first as String);
        hours = parseHours(j['hourly']);
        _fetchedAt = DateTime.now();
        _at = pos;
        place = PlaceNames.instance.of(pos.latitude, pos.longitude);
        notifyListeners();
      }
    } catch (_) {
      // Offline: keep the last values and try again on the next tick. The
      // hours that have passed go from the screen.
      notifyListeners();
    } finally {
      _loading = false;
    }
  }

  static List<HourWeather> parseHours(Object? json) {
    if (json is! Map) return const [];
    final time = json['time'], temp = json['temperature_2m'];
    final code = json['weather_code'];
    if (time is! List || temp is! List || code is! List) return const [];
    return [
      for (var i = 0; i < time.length; i++)
        if (i < temp.length && i < code.length)
          if ((DateTime.tryParse('${time[i]}'), temp[i], code[i]) case (
            final DateTime at,
            final num t,
            final num c,
          ))
            HourWeather(at, t.toDouble(), c.toInt()),
    ];
  }

  /// The next hours after now, at most [count].
  List<HourWeather> nextHours(int count) {
    final now = DateTime.now();
    return hours.where((h) => h.at.isAfter(now)).take(count).toList();
  }

  /// True after sunset / before sunrise. Falls back to 6pm–6am.
  bool get isNight => isNightAt(DateTime.now());

  bool isNightAt(DateTime now) {
    final rise = sunrise, set = sunset;
    if (rise != null && set != null) {
      final r = DateTime(now.year, now.month, now.day, rise.hour, rise.minute);
      final s = DateTime(now.year, now.month, now.day, set.hour, set.minute);
      return now.isBefore(r) || now.isAfter(s);
    }
    return now.hour >= 18 || now.hour < 6;
  }

  (IconData, String) get condition {
    final c = code;
    if (c == null) return (Icons.cloud_queue_rounded, 'Waiting for location');
    return describe(c, night: isNight);
  }

  /// The word for the weather with the area, such as "Cloudy · Nugegoda".
  String get conditionAndPlace => [condition.$2, ?place].join(' · ');

  static (IconData, String) describe(int c, {required bool night}) {
    if (c == 0) {
      return (night ? Icons.nightlight_round : Icons.wb_sunny_rounded, 'Clear');
    }
    if (c <= 2) return (Icons.wb_cloudy_rounded, 'Partly cloudy');
    if (c == 3) return (Icons.cloud_rounded, 'Cloudy');
    if (c <= 48) return (Icons.foggy, 'Fog');
    if (c <= 57) return (Icons.grain_rounded, 'Drizzle');
    if (c <= 67) return (Icons.water_drop_rounded, 'Rain');
    if (c <= 77) return (Icons.ac_unit_rounded, 'Snow');
    if (c <= 82) return (Icons.umbrella_rounded, 'Showers');
    return (Icons.thunderstorm_rounded, 'Thunderstorm');
  }
}

/// The forecast for one hour.
class HourWeather {
  const HourWeather(this.at, this.temp, this.code);

  final DateTime at;
  final double temp;
  final int code;
}
