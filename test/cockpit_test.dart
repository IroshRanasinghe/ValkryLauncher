// The home screens on offer and the street map they draw.
import 'dart:io';
import 'dart:typed_data';

import 'package:car_launcher/screens/cockpit_layouts.dart';
import 'package:car_launcher/screens/setup_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/map_tiles.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/vector_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

// Maradana, Colombo. Map data © OpenStreetMap contributors.
Uint8List _fixture(int x, int y) =>
    File('test/fixtures/$x-$y.pbf').readAsBytesSync();

Position _at(double lat, double lon) => Position(
  latitude: lat,
  longitude: lon,
  timestamp: DateTime(2026),
  accuracy: 4,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  setUpAll(() async {
    await loadFonts();
    for (final x in [11826, 11827]) {
      for (final y in [7875, 7876]) {
        MapTiles.instance.put(x, y, _fixture(x, y));
      }
    }
  });
  tearDown(() => DriveTracker.instance.lastPosition = null);

  test('finds the square a place is in', () {
    final (x, y) = tileAt(6.9292, 79.8655, 14);
    expect(x, closeTo(11826.7676, 0.001));
    expect(y, closeTo(7875.8729, 0.001));
  });

  test('reads roads, water and place names from a map square', () {
    final t = decodeTile(_fixture(11826, 7875));
    for (final k in [
      MapKind.main,
      MapKind.road,
      MapKind.street,
      MapKind.rail,
    ]) {
      expect(t.shapes[k], isNotEmpty, reason: '$k');
    }
    expect(t.labels.map((l) => l.text), contains('Maradana'));
  });

  test('a damaged square is refused', () {
    expect(
      () => decodeTile(Uint8List.fromList('<html>no map</html>'.codeUnits)),
      throwsA(anything),
    );
  });

  for (final l in HomeLayout.available) {
    const car = {
      'carPhoto': 'grey',
      'carBrand': 'Toyota',
      'carModelName': 'Aqua',
      'userName': 'Nimal',
    };
    testWidgets('${l.name} in Maradana', (t) async {
      await shoot(
        t,
        '${l.name}_map',
        prefs: {'layout': l.name, 'setupPillHidden': false, ...car},
        before: () async {
          DriveTracker.instance
            ..lastPosition = _at(6.9292, 79.8655)
            ..speedKmh = 0
            ..headingDeg = null;
        },
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('${l.name} driving with a route, by day', (t) async {
      await shoot(
        t,
        '${l.name}_route',
        night: false,
        navigating: true,
        prefs: {'layout': l.name, 'speedLimit': 60, ...car},
        before: () async =>
            DriveTracker.instance.lastPosition = _at(6.9292, 79.8655),
      );
      expect(t.takeException(), isNull);
    });

    // Other head unit shapes: nothing may overflow.
    for (final size in const [
      Size(1024, 600),
      Size(800, 480),
      Size(1920, 720),
    ]) {
      testWidgets('${l.name} fits ${size.width}x${size.height}', (t) async {
        await shoot(
          t,
          '${l.name}_${size.width.round()}',
          prefs: {'layout': l.name, ...car},
          size: size,
        );
        expect(t.takeException(), isNull);
      });
    }
  }

  test('every accent colour is used exactly as chosen', () async {
    for (final a in AccentChoice.values.where((a) => a.color != null)) {
      SharedPreferences.setMockInitialValues({'flutter.accent': a.name});
      await AppSettings.load();
      for (final l in [HomeLayout.cockpit, HomeLayout.neon]) {
        expect(CockpitLook.of(l).accent, a.color, reason: a.name);
      }
    }
  });

  test('the designs keep their own colour until an accent is chosen', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    expect(CockpitLook.of(HomeLayout.cockpit).accent, CockpitLook.blue);
    expect(CockpitLook.of(HomeLayout.neon).accent, CockpitLook.purple);
  });

  // As in the light and dark themes of the rest of the app.
  for (final l in HomeLayout.available) {
    for (final night in [true, false]) {
      testWidgets('${l.name} ${night ? 'at night' : 'by day'}', (t) async {
        await shoot(
          t,
          '${l.name}_${night ? 'night' : 'day'}',
          night: night,
          prefs: {
            'layout': l.name,
            'carPhoto': 'grey',
            'carModelName': 'Aqua',
            'userName': 'Nimal',
          },
          before: () async =>
              DriveTracker.instance.lastPosition = _at(6.9292, 79.8655),
        );
        expect(t.takeException(), isNull);
      });
    }
  }

  test('every layout is light by day and dark at night', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    for (final l in HomeLayout.available) {
      expect(CockpitLook.of(l, night: false).night, isFalse);
      expect(CockpitLook.of(l).night, isTrue);
    }
  });

  for (final accent in ['orange', 'green', 'red', 'car']) {
    for (final l in [HomeLayout.halo, HomeLayout.cockpit, HomeLayout.neon]) {
      testWidgets('${l.name} in $accent', (t) async {
        await shoot(
          t,
          '${l.name}_$accent',
          prefs: {
            'layout': l.name,
            'accent': accent,
            'carPhoto': 'grey',
            'carColor': 0xFF5E5E62,
          },
          before: () async =>
              DriveTracker.instance.lastPosition = _at(6.9292, 79.8655),
        );
        final look = CockpitLook.of(l);
        if (accent != 'car') {
          expect(look.accent, AppSettings.instance.accentColor);
        }
        expect(CockpitLook.of(l), same(look));
      });
    }
  }

  testWidgets('setup', (t) async {
    await shoot(t, 'setup', prefs: {}, screen: const SetupScreen());
    expect(t.takeException(), isNull);
  });
}
