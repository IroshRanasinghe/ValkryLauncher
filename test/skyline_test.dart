// The Skyline home layout, set up like the design it was made from, and Side
// dock, which is built from the same pieces.
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/weather_service.dart';
import 'package:car_launcher/widgets/dock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

const _prefs = {'layout': 'skyline', 'carPhoto': 'red'};

void main() {
  setUpAll(loadFonts);
  tearDown(() {
    activeDockSlot.value = null;
    WeatherService.instance.sunset = null;
  });

  testWidgets('as designed', (t) async {
    await shoot(
      t,
      'skyline_design',
      prefs: _prefs,
      size: const Size(2120, 1138),
      before: () async {
        t.binding.defaultBinaryMessenger.setMockStreamHandler(
          const EventChannel('car_launcher/media'),
          MockStreamHandler.inline(
            onListen: (_, sink) =>
                sink.success({'access': true, 'active': false}),
          ),
        );
        activeDockSlot.value = 'radio';
        DriveTracker.instance
          ..speedKmh = 72
          ..tripKm = 3.8
          ..driveTime = const Duration(hours: 1, minutes: 3)
          ..headingDeg = 0;
        WeatherService.instance
          ..temp = 25
          ..high = 28
          ..low = 25
          ..code = 95
          ..sunset = DateTime(2026, 10, 25, 17, 51);
      },
    );
    expect(t.takeException(), isNull);
  });

  for (final layout in ['skyline', 'sideDock']) {
    testWidgets('$layout: the dock has every app', (t) async {
      await shoot(
        t,
        '${layout}_dock',
        prefs: {..._prefs, 'layout': layout},
        size: const Size(800, 480),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
      await t.pump(const Duration(seconds: 1));

      for (final slot in dockSlots) {
        expect(find.text(slot.label), findsOneWidget, reason: slot.id);
      }
      expect(find.text('Apps'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
