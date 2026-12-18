// When the welcome screen shows, and what may close it.
import 'dart:async';

import 'package:car_launcher/screens/start_splash.dart';
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/car_start.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/welcome_voice.dart';
import 'package:car_launcher/services/wheel_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const system = MethodChannel('car_launcher/system');
  String? start;
  var ready = true;

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'splashStyle': 'ignition'});
    await AppSettings.load();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      system,
      (c) async => switch (c.method) {
        'consumeCarStart' => start,
        'screenReady' => ready,
        _ => null,
      },
    );
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigator,
        home: const Scaffold(body: Text('home')),
      ),
    );
  }

  Future<void> pumpFor(WidgetTester t, int ms) async {
    for (var i = 0; i < ms; i += 100) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  setUp(() {
    start = null;
    ready = true;
    StartSplash.forget();
  });

  final splash = find.byType(StartSplash);

  testWidgets('shows after a short sleep, and closes by itself', (t) async {
    await open(t);
    start = 'wake';
    await CarStart.check();
    await pumpFor(t, 500);
    expect(splash, findsOneWidget);
    await pumpFor(t, 6000);
    expect(splash, findsNothing);
  });

  testWidgets('does not show again while the launcher runs', (t) async {
    await open(t);
    await CarStart.check();
    await pumpFor(t, 500);
    expect(splash, findsNothing);
  });

  testWidgets('shows each time the launcher is opened', (t) async {
    await open(t);
    await CarStart.check(opened: true);
    await pumpFor(t, 500);
    expect(splash, findsOneWidget);
    await pumpFor(t, 6000);
    expect(splash, findsNothing);
  });

  testWidgets('a car start right after opening shows it only once', (t) async {
    await open(t);
    await CarStart.check(opened: true);
    await pumpFor(t, 6500);
    expect(splash, findsNothing);
    start = 'wake';
    await CarStart.check();
    await pumpFor(t, 500);
    expect(splash, findsNothing);
  });

  testWidgets('Home, sent by units as they wake, does not close it', (t) async {
    await open(t);
    unawaited(
      appNavigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('other')),
      ),
    );
    await pumpFor(t, 500);
    unawaited(StartSplash.show());
    await pumpFor(t, 500);
    goToDashboard();
    await pumpFor(t, 1000);
    expect(splash, findsOneWidget);
    // Afterwards the dashboard is there, not the page that was open.
    await pumpFor(t, 6000);
    expect(splash, findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('other'), findsNothing);
  });

  testWidgets('its time starts once the boot logo is gone', (t) async {
    await open(t);
    ready = false;
    unawaited(StartSplash.show());
    await pumpFor(t, 8000);
    expect(splash, findsOneWidget);
    ready = true;
    await pumpFor(t, 3000);
    expect(splash, findsOneWidget);
    await pumpFor(t, 3000);
    expect(splash, findsNothing);
  });

  testWidgets('a unit that never says it is ready still gets home', (t) async {
    await open(t);
    ready = false;
    unawaited(StartSplash.show());
    await pumpFor(t, 22000);
    expect(splash, findsNothing);
  });

  List<List<Object?>> listen(WidgetTester t) {
    final played = <List<Object?>>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/voice'),
      (c) async {
        if (c.method == 'speak') {
          played.add((c.arguments as Map)['files'] as List<Object?>);
        }
        return 'done';
      },
    );
    return played;
  }

  testWidgets('a short stop is silent', (t) async {
    await open(t);
    final played = listen(t);
    start = 'wake';
    await CarStart.check();
    await pumpFor(t, 500);
    expect(splash, findsOneWidget);
    expect(played, isEmpty);
    await pumpFor(t, 6000);
  });

  testWidgets('just opening the launcher is silent', (t) async {
    await open(t);
    final played = listen(t);
    await CarStart.check(opened: true);
    await pumpFor(t, 500);
    expect(splash, findsOneWidget);
    expect(played, isEmpty);
    await pumpFor(t, 6000);
  });

  testWidgets('at home: the chime, even before the voice is downloaded', (
    t,
  ) async {
    await open(t);
    AppSettings.instance.welcomeChime = WelcomeChime.soft;
    final played = listen(t);
    await t.runAsync(() => WelcomeVoice.play());
    expect(played, [
      ['assets/voice/chime_soft.ogg'],
    ]);
  });

  testWidgets('a car start: silent welcome screen, then at home the chime', (
    t,
  ) async {
    await open(t);
    AppSettings.instance.welcomeChime = WelcomeChime.soft;
    final played = listen(t);
    start = 'start';
    await CarStart.check();
    await pumpFor(t, 500);
    expect(splash, findsOneWidget);
    expect(played, isEmpty);
    await pumpFor(t, 8000);
    expect(splash, findsNothing);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await pumpFor(t, 500);
    expect(played, [
      ['assets/voice/chime_soft.ogg'],
    ]);
  });
}
