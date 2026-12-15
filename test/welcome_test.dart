// Welcome screen and car / driver settings.
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/start_splash.dart';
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

  testWidgets('welcome screen', (t) async {
    await shoot(
      t,
      'welcome',
      prefs: {
        'userName': 'Kasun',
        'carBrand': 'Toyota',
        'carModelName': 'Aqua',
        'carYear': '2015',
        'carPlate': 'CAB-1234',
      },
      screen: const StartSplash(seconds: 3),
    );
  });

  testWidgets('welcome screen with nothing set', (t) async {
    await shoot(
      t,
      'welcome_blank',
      prefs: {},
      screen: const StartSplash(seconds: 3),
    );
  });

  testWidgets('car settings', (t) async {
    await shoot(
      t,
      'settings_car',
      prefs: {'userName': 'Kasun', 'carYear': '2015'},
      screen: const SettingsScreen(section: SettingsSection.car),
    );
  });

  testWidgets('welcome screen with the Aqua photo', (t) async {
    await shoot(
      t,
      'welcome_aqua_photo',
      prefs: {
        'userName': 'Kasun',
        'carBrand': 'Toyota',
        'carModelName': 'Aqua',
        'carPhoto': 'red',
      },
      screen: const StartSplash(seconds: 3),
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
