// Renders every home layout to a PNG (test/goldens/) so the screens can be
// checked without a device. Update with:
//   flutter test --update-goldens test/
import 'package:car_launcher/screens/gps_status_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  for (final l in HomeLayout.values) {
    testWidgets('layout ${l.name}', (t) async {
      await shoot(t, 'layout_${l.name}', prefs: {'layout': l.name});
    });
  }

  // The new layouts with a car picture and a route, as on the head unit.
  for (final l in [
    HomeLayout.minimal,
    HomeLayout.carMap,
    HomeLayout.mapFirst,
    HomeLayout.showroom,
    HomeLayout.twinDials,
    HomeLayout.glassTrio,
    HomeLayout.parked,
    HomeLayout.sideRail,
    HomeLayout.ribbon,
  ]) {
    testWidgets('layout ${l.name} with the Aqua and a route', (t) async {
      await shoot(
        t,
        'layout_${l.name}_aqua',
        prefs: {'layout': l.name, 'carPhoto': 'red'},
        navigating: true,
      );
    });
  }

  testWidgets('home with the Aqua photo', (t) async {
    await shoot(t, 'home_aqua_photo', prefs: {'carPhoto': 'red'});
  });

  // The sides the driver can turn the car to.
  for (final (side, angle) in [
    ('front', 90),
    ('left', 180),
    ('rear', 270),
    ('corner', 40),
  ]) {
    for (final night in [true, false]) {
      final name = 'home_aqua_${side}_${night ? 'night' : 'day'}';
      testWidgets(name, (t) async {
        await shoot(
          t,
          name,
          prefs: {'layout': 'showroom', 'carPhoto': 'grey', 'carAngle': angle},
          night: night,
        );
      });
    }
  }

  testWidgets('settings page', (t) async {
    await shoot(
      t,
      'settings',
      prefs: {'layout': 'classic'},
      screen: const SettingsScreen(),
    );
  });

  testWidgets('GPS status', (t) async {
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('car_launcher/gnss'),
      MockStreamHandler.inline(
        onListen: (_, sink) => sink.success({
          'supported': true,
          'enabled': true,
          'firstFixMs': 4000,
          'accuracy': 3.0,
          'fixAgeMs': 500,
          'restarts': 0,
          'satellites': [
            for (var i = 0; i < 24; i++)
              {
                'id': 3 + i * 2,
                'system': const [1, 5, 6, 3][i % 4],
                'cn0': 42.0 - i * 1.2,
                'used': i < 14,
              },
          ],
        }),
      ),
    );
    await shoot(
      t,
      'gps_status',
      prefs: {'carPhoto': 'grey'},
      screen: const GpsStatusScreen(),
    );
  });

  testWidgets('settings look page with car on screen', (t) async {
    await shoot(
      t,
      'settings_look_car',
      prefs: {'carPhoto': 'grey', 'suspension': 'custom'},
      screen: const SettingsScreen(section: SettingsSection.look),
    );
  });
}
