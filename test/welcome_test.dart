// Welcome screen and car / driver settings.
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/splash_gauge.dart';
import 'package:car_launcher/screens/splash_headlights.dart';
import 'package:car_launcher/screens/start_splash.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('greeting by time of day', () {
    expect(greetingFor(DateTime(2026, 1, 1, 7)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 13)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 1, 1, 19)), 'Good evening');
    expect(greetingFor(DateTime(2026, 1, 1, 23)), 'Good night');
  });

  const aqua = {
    'userName': 'Kasun',
    'carBrand': 'Toyota',
    'carModelName': 'Aqua',
  };
  const plate = {'carYear': '2015', 'carPlate': 'CAB-1234'};
  const long = {
    'userName': 'Kasun',
    'carBrand': 'Mitsubishi',
    'carModelName': 'Outlander PHEV',
    'carYear': '2015',
    'engineSize': '1500 cc',
    'carPlate': 'CAB-1234',
    'carPhoto': 'grey',
  };
  for (final style in SplashStyle.values) {
    final prefix = style == SplashStyle.showroom ? 'welcome' : style.name;
    for (final (name, prefs, size) in <(String, Map<String, Object>, Size?)>[
      ('', {...aqua, ...plate}, null),
      ('_blank', {}, null),
      ('_aqua_photo', {...aqua, 'carPhoto': 'red'}, null),
      ('_800', long, const Size(800, 480)),
      ('_1024', long, const Size(1024, 600)),
      ('_1920', long, const Size(1920, 720)),
      ('_portrait', long, const Size(768, 1024)),
    ]) {
      testWidgets('welcome screen $prefix$name', (t) async {
        await shoot(
          t,
          '$prefix$name',
          prefs: {...prefs, 'splashStyle': style.name},
          size: size,
          screen: const StartSplash(seconds: 3),
        );
      });
    }
  }

  test('the headlights start off and end fully on', () {
    expect(SplashHeadlights.lampsAt(0), 0);
    expect(SplashHeadlights.lampsAt(1), 1);
  });

  test('the rev counter reaches the red line and settles at idle', () {
    expect(SplashGauge.revsAt(0), 0);
    expect(SplashGauge.revsAt(0.31), 8);
    expect(SplashGauge.revsAt(1), closeTo(0.9, 0.001));
  });

  testWidgets('car settings', (t) async {
    await shoot(
      t,
      'settings_car',
      prefs: {'userName': 'Kasun', 'carYear': '2015'},
      screen: const SettingsScreen(section: SettingsSection.car),
    );
  });

  testWidgets('car settings with the Aqua photo', (t) async {
    await shoot(
      t,
      'settings_car_aqua_photo',
      prefs: {'carPhoto': 'blue'},
      screen: const SettingsScreen(section: SettingsSection.car),
    );
  });
}
