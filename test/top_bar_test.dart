// The greeting and the buttons every home layout has.
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/quick_panel.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  for (final l in HomeLayout.available) {
    testWidgets('${l.name} greets the driver and has every button', (t) async {
      // Sets up the platform and settings; then the screen stays up.
      await shoot(
        t,
        '${l.name}_long_name',
        prefs: {
          'layout': l.name,
          'userName': 'Nimal Wickramasinghe',
          'carModelName': 'Land Cruiser Prado',
        },
        size: const Size(800, 480),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
      await t.pump(const Duration(seconds: 1));

      expect(find.textContaining(', Nimal Wickramasinghe'), findsOneWidget);
      for (final b in [
        'Reverse camera',
        'Voice command',
        'Split screen',
        'Search apps',
        'Radio',
        'Mobile signal',
        'Wi-Fi',
        'Bluetooth',
        'Theme: Auto',
        'Quick settings',
        'Settings',
      ]) {
        expect(find.byTooltip(b), findsOneWidget, reason: b);
      }
      // Each tap takes the next theme, and after the last the first again.
      for (final (name, choice) in [
        ('Day', ThemeChoice.day),
        ('Night', ThemeChoice.night),
        ('Follow car', ThemeChoice.followCar),
        ('Auto', ThemeChoice.auto),
      ]) {
        await t.tap(find.byTooltip(RegExp('^Theme: ')));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(AppSettings.instance.theme, choice);
        expect(find.byTooltip('Theme: $name'), findsOneWidget);
        expect(find.text('Theme: $name'), findsOneWidget);
      }
      await t.tap(find.byTooltip('Quick settings'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(QuickPanel), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
