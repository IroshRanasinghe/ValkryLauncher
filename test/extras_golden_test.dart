// Screens added for audio, trip computer and settings pages.
import 'package:car_launcher/screens/media_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/trip_computer.dart';
import 'package:car_launcher/services/speed_volume.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('speed volume steps', () {
    expect(SpeedVolume.boostFor(30, 2), 0);
    expect(SpeedVolume.boostFor(45, 2), 1);
    expect(SpeedVolume.boostFor(100, 2), 3);
    expect(SpeedVolume.boostFor(200, 1), 3); // capped at level + 2
    expect(SpeedVolume.boostFor(100, 0), 0);
  });

  testWidgets('trip computer', (t) async {
    await shoot(
      t,
      'trip_computer',
      prefs: {},
      screen: const TripComputerScreen(),
    );
  });

  testWidgets('music screen without access', (t) async {
    await shoot(t, 'media_music', prefs: {}, screen: const MediaScreen());
  });

  testWidgets('driving settings', (t) async {
    await shoot(
      t,
      'settings_driving',
      prefs: {'floatingSpeed': true, 'autoBrightness': true},
      screen: const SettingsScreen(section: SettingsSection.driving),
    );
  });

  testWidgets('look settings', (t) async {
    await shoot(
      t,
      'settings_look',
      prefs: {'screensaverMinutes': 3},
      screen: const SettingsScreen(section: SettingsSection.look),
    );
  });
}
