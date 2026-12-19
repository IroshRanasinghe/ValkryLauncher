// Every home layout and the main screens, on the screen sizes head units
// come in. A layout that overflows fails here. The screens are also written
// to test/goldens/sizes/ to look at.
import 'package:car_launcher/screens/apps_screen.dart';
import 'package:car_launcher/screens/gps_status_screen.dart';
import 'package:car_launcher/screens/media_screen.dart';
import 'package:car_launcher/screens/phone_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/trip_computer.dart';
import 'package:car_launcher/screens/trips_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

/// Logical sizes (dp) of common head units, landscape and portrait.
const sizes = {
  '800x480': Size(800, 480),
  '1024x600': Size(1024, 600),
  '1280x480': Size(1280, 480),
  '1280x720': Size(1280, 720),
  '1920x720': Size(1920, 720),
  '1920x1080': Size(1920, 1080),
  '600x1024': Size(600, 1024),
  '720x1280': Size(720, 1280),
  '768x1024': Size(768, 1024),
};

void main() {
  setUpAll(loadFonts);

  final screens = <String, (Map<String, Object>, Widget?)>{
    for (final l in HomeLayout.values)
      'layout_${l.name}': ({'layout': l.name, 'carPhoto': 'grey'}, null),
    'settings': (const {}, const SettingsScreen()),
    for (final s in SettingsSection.values)
      'settings_${s.name}': (const {}, SettingsScreen(section: s)),
    'trips': (const {}, const TripsScreen()),
    'trip_computer': (const {}, const TripComputerScreen()),
    'phone': (const {}, const PhoneScreen()),
    'music': (const {}, const MediaScreen()),
    'radio': (const {}, const MediaScreen(tab: MediaTab.radio)),
    'apps': (const {}, const AppsScreen()),
    'gps': (const {}, const GpsStatusScreen()),
  };

  for (final MapEntry(key: name, value: (prefs, screen)) in screens.entries) {
    for (final MapEntry(key: sizeName, value: size) in sizes.entries) {
      testWidgets('$name fits $sizeName', (t) async {
        t.binding.defaultBinaryMessenger.setMockStreamHandler(
          const EventChannel('car_launcher/gnss'),
          MockStreamHandler.inline(onListen: (_, _) {}),
        );
        await shoot(
          t,
          'sizes/${name}_$sizeName',
          prefs: {'layout': 'classic', ...prefs},
          screen: screen,
          size: size,
        );
      });
    }
  }
}
