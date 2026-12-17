// The name of the area beside the weather, on every layout.
import 'dart:convert';

import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/place_names.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);
  setUp(() => HomeLayout.allowHidden = true);
  final w = WeatherService.instance;
  tearDown(() {
    HomeLayout.allowHidden = false;
    w.place = null;
  });

  test('the area follows the word for the weather', () {
    w.code = 3;
    expect(w.conditionAndPlace, 'Cloudy');
    w.place = 'Nugegoda';
    expect(w.conditionAndPlace, 'Cloudy · Nugegoda');
  });

  test('the area is looked up, and again after a long drive', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final d = DriveTracker.instance;
    var forecasts = 0;
    PlaceNames.online = true;
    PlaceNames.client = MockClient(
      (r) async => http.Response(
        jsonEncode({
          'address': {
            'suburb': r.url.queryParameters['lat'] == '6.872'
                ? 'Nugegoda'
                : 'Kadawatha',
          },
        }),
        200,
      ),
    );
    addTearDown(() {
      PlaceNames.online = false;
      PlaceNames.client = null;
      d.lastPosition = null;
    });
    Position at(double lat) => Position(
      latitude: lat,
      longitude: 79.889,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 100));
    await http.runWithClient(
      () async {
        w.start();
        d.lastPosition = at(6.872);
        w.locationChanged();
        await settle();
        expect(w.place, 'Nugegoda');
        expect(forecasts, 1);

        // Far away, but the last update was only just now.
        d.lastPosition = at(7.001);
        w.locationChanged();
        await settle();
        expect(forecasts, 1);

        w.locationChanged(now: DateTime.now().add(const Duration(minutes: 2)));
        await settle();
        expect(forecasts, 2);
        expect(w.place, 'Kadawatha');
      },
      () => MockClient((r) async {
        forecasts++;
        return http.Response(
          jsonEncode({
            'current': {'temperature_2m': 29, 'weather_code': 3},
            'daily': {
              'temperature_2m_max': [31],
              'temperature_2m_min': [24],
              'sunrise': ['2026-12-17T06:15'],
              'sunset': ['2026-12-17T17:58'],
            },
          }),
          200,
        );
      }),
    );
  });

  const long = 'Sri Jayawardenepura Kotte Municipal Council Area';
  for (final l in [
    HomeLayout.classic,
    HomeLayout.halo,
    HomeLayout.dashboard,
    HomeLayout.minimal,
    HomeLayout.cockpit,
    HomeLayout.neon,
    HomeLayout.calm,
    HomeLayout.ribbon,
    HomeLayout.parked,
    HomeLayout.showroom,
  ]) {
    for (final (name, place, size) in const [
      ('wide', 'Nugegoda', null),
      ('1024', 'Nugegoda', Size(1024, 600)),
      ('800_long', long, Size(800, 480)),
    ]) {
      // Calm is hidden and already too wide for 800 without a name.
      if (l == HomeLayout.calm && size?.width == 800) continue;
      testWidgets('${l.name} shows the area, $name', (t) async {
        await shoot(
          t,
          'place_${l.name}_$name',
          size: size,
          prefs: {'layout': l.name, 'carPhoto': 'grey', 'carModelName': 'Aqua'},
          before: () async => w.place = place,
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
        await t.pump(const Duration(seconds: 1));
        expect(
          find.textContaining(RegExp(place, caseSensitive: false)),
          findsOneWidget,
        );
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
