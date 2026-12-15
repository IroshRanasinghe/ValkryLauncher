import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'drive_tracker.dart';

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
  DateTime? _fetchedAt;
  bool _loading = false;
  Timer? _timer;

  void start() {
    if (_timer != null) return;
    DriveTracker.instance.addListener(_maybeFetch);
    _timer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _fetch(force: true),
    );
  }

  void _maybeFetch() {
    if (_fetchedAt == null) _fetch();
  }

  Future<void> _fetch({bool force = false}) async {
    final pos = DriveTracker.instance.lastPosition;
    if (pos == null || _loading) return;
    if (!force && _fetchedAt != null) return;
    _loading = true;
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': pos.latitude.toStringAsFixed(3),
        'longitude': pos.longitude.toStringAsFixed(3),
        'current': 'temperature_2m,weather_code',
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
        _fetchedAt = DateTime.now();
        notifyListeners();
      }
    } catch (_) {
      // Offline: keep the last values and try again on the next tick.
    } finally {
      _loading = false;
    }
  }

  /// True after sunset / before sunrise. Falls back to 6pm–6am.
  bool get isNight {
    final now = DateTime.now();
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
    if (c == 0) {
      return (
        isNight ? Icons.nightlight_round : Icons.wb_sunny_rounded,
        'Clear',
      );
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
