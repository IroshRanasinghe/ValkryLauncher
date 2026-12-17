// The wave that moves with the music in every layout, and a tap on the music
// card opening what is playing.
import 'package:car_launcher/screens/cockpit_layouts.dart';
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/native_bridge.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/home_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  for (final layout in HomeLayout.available) {
    for (final (name, size) in const [
      ('wide', null),
      ('800', Size(800, 480)),
      ('1024', Size(1024, 600)),
      ('1920', Size(1920, 720)),
    ]) {
      testWidgets('${layout.name} has the wave, $name', (t) async {
        await shoot(
          t,
          'wave_${layout.name}_$name',
          size: size,
          prefs: {'layout': layout.name},
        );
        expect(t.takeException(), isNull);
        t.view.physicalSize = size ?? const Size(1280, 720);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(SoundWave), findsOneWidget);
        expect(t.getSize(find.byType(SoundWave)).width, greaterThan(24));
        expect(t.getSize(find.byType(SoundWave)).height, greaterThan(20));
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  for (final layout in HomeLayout.available) {
    testWidgets('${layout.name}: the wave asks once, then opens the player', (
      t,
    ) async {
      final asked = <String>[];
      await shoot(t, 'wave_tap', prefs: {'layout': layout.name});
      for (final ch in ['car_launcher/extra', 'car_launcher/system']) {
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel(ch),
          (call) async {
            if (call.method == 'soundPermission') asked.add(call.method);
            if (call.method == 'openMediaApp') asked.add(call.method);
            return call.method == 'soundPermission' ? false : null;
          },
        );
      }
      await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byType(SoundWave));
      await t.pump(const Duration(seconds: 1));
      expect(asked, ['soundPermission']);
      await t.tap(find.byType(SoundWave));
      await t.pump(const Duration(seconds: 1));
      expect(asked, ['soundPermission', 'openMediaApp']);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final layout in HomeLayout.available) {
    testWidgets('${layout.name}: a drag and a tap on the line seek', (t) async {
      await shoot(t, 'wave_tap', prefs: {'layout': layout.name});
      final calls = <(String, Object?)>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/system'),
        (call) async {
          if (call.method == 'mediaSeek') {
            calls.add((call.method, (call.arguments as Map)['position']));
          }
          if (call.method == 'openMediaApp') calls.add((call.method, null));
          return null;
        },
      );
      await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      final line = t.getRect(
        find.descendant(
          of: find.byType(MediaProgress),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      await t.tapAt(line.center);
      await t.pump();
      expect(calls.single.$1, 'mediaSeek');
      expect(calls.single.$2, closeTo(107500, 2000));
      calls.clear();
      await t.dragFrom(line.centerLeft, Offset(line.width + 60, 0));
      await t.pump();
      expect(calls, [('mediaSeek', 215000)]);
      expect(AppSettings.instance.layout, layout); // not a swipe
      await t.pump(const Duration(seconds: 3));
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a player that cannot seek leaves taps to the card', (t) async {
    var card = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: GestureDetector(
            onTap: () => card++,
            child: const SizedBox(
              width: 300,
              child: MediaProgress(
                np: NowPlaying(
                  access: true,
                  active: true,
                  duration: Duration(minutes: 3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byType(LinearProgressIndicator));
    expect(card, 1);
  });

  for (final own in ['builtin:radio', 'builtin:music']) {
    testWidgets('opens $own when the own player plays it', (t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/system'),
        (call) async => call.method == 'openMediaApp' ? own : null,
      );
      builtinApps[own] = ('', '', (_) => Text('screen $own'));
      addTearDown(() => builtinApps.remove(own));
      await t.pumpWidget(
        MaterialApp(navigatorKey: appNavigator, home: const Text('home')),
      );
      await NativeBridge.openMediaApp();
      await t.pumpAndSettle();
      expect(find.text('screen $own'), findsOneWidget);
    });
  }
}
