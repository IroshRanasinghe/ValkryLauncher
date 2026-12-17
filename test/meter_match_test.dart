import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/units.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final d = DriveTracker.instance;

  Future<void> load([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
  }

  tearDown(() => d.speedKmh = 0);

  // Runs before any adapter speed: that counts as live for three seconds.
  testWidgets('GPS speed is raised to match the meter', (t) async {
    await load();
    d.speedKmh = 50;
    expect(Units.speedNumber(d.shownKmh), '50');

    AppSettings.instance.meterAt50 = 58;
    expect(Units.speedNumber(d.shownKmh), '58');
    expect(d.speedKmh, 50, reason: 'trips keep the measured speed');
    d.speedKmh = 100;
    expect(Units.speedNumber(d.shownKmh), '116');
    d.speedKmh = 0;
    expect(d.shownKmh, 0);
  });

  testWidgets('picked in the driving settings', (t) async {
    await load();
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(home: SettingsScreen(section: SettingsSection.driving)),
    );
    await t.tap(find.text("Match my car's meter"));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('58'));
    await t.tap(find.text('58'));
    await t.pumpAndSettle();
    expect(AppSettings.instance.meterAt50, 58);
    expect(t.takeException(), isNull);
  });

  testWidgets('the adapter speed is shown as it is', (t) async {
    await load({'meterAt50': 58});
    d.setObdSpeed(50);
    expect(d.shownKmh, 50);
  });
}
