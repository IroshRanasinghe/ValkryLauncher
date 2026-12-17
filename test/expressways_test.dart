import 'package:car_launcher/screens/expressways_screen.dart';
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/more_layouts.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/expressways.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'golden_helpers.dart';

Position _at(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  setUpAll(loadFonts);
  tearDown(() => DriveTracker.instance.lastPosition = null);

  test('neighbouring interchanges are a believable distance apart', () {
    for (final e in expressways) {
      final stops = e.interchanges.where((i) => i.canNavigate).toList();
      for (var n = 1; n < stops.length; n++) {
        final km = stops[n].kmFrom(stops[n - 1].lat!, stops[n - 1].lng!);
        expect(km, inInclusiveRange(1, 25), reason: stops[n].name);
      }
    }
  });

  test('nearest entrance comes first and shared ones are listed once', () {
    final near = nearestInterchanges(6.0535, 80.2210); // Galle
    expect(near.first.$1.name, 'Pinnaduwa');
    expect(expresswayCodes(near.first.$1), 'E01');
    expect(near.where((p) => p.$1.name == 'Kottawa'), hasLength(1));
    expect(near.where((p) => p.$1.name == 'Kerawalapitiya'), isEmpty);
  });

  testWidgets('lists the entrances and navigates to one', (t) async {
    MethodCall? sent;
    await shoot(t, 'layout_dashboard', prefs: {'layout': 'dashboard'});
    await shoot(
      t,
      'expressways_southern',
      prefs: {},
      screen: const ExpresswaysScreen(),
    );
    DriveTracker.instance.lastPosition = _at(6.9271, 79.8612);
    await shoot(
      t,
      'expressways_nearest',
      prefs: {},
      screen: const ExpresswaysScreen(),
    );

    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/more'),
      (call) async {
        if (call.method == 'navigate') sent = call;
        return call.method == 'navigate' ? true : null;
      },
    );
    await t.pumpWidget(const MaterialApp(home: ExpresswaysScreen()));
    await t.tap(find.text('E02  Outer Circular'));
    await t.pumpAndSettle();
    expect(find.text('Kottawa – Kerawalapitiya'), findsOneWidget);
    await t.tap(find.text('Kadawatha'));
    await t.pump();
    expect((sent!.arguments as Map)['query'], '7.00461,79.96349');
    sent = null;
    await t.tap(find.text('Kerawalapitiya'));
    await t.pump();
    expect(sent, isNull);
  });

  testWidgets('the dashboard button opens the list', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: WhereToCard(expressways: true))),
    );
    await t.tap(find.text('Highway'));
    await t.pumpAndSettle();
    expect(find.byType(ExpresswaysScreen), findsOneWidget);
  });

  testWidgets('the Cockpit search bar opens the list', (t) async {
    await shoot(t, 'layout_cockpit', prefs: {'layout': 'cockpit'});
    await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Highway'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ExpresswaysScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stop timers
  });
}
