// "Resume music" on car start: which player carries on.
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/car_start.dart';
import 'package:car_launcher/services/native_bridge.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const own = 'lk.codezync.car_launcher';
  final calls = <String>[];

  Future<void> resume(
    WidgetTester t,
    Map<String, Object> prefs, {
    bool saved = true,
    bool session = false,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
    calls.clear();
    for (final ch in ['system', 'extra']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('car_launcher/$ch'),
        (c) async {
          calls.add(c.method);
          return switch (c.method) {
            'resumePlayer' => saved,
            'mediaCommand' => session,
            'launch' => true,
            _ => null,
          };
        },
      );
    }
    builtinApps['builtin:music'] = ('Music', '', (_) => const Text('MUSIC'));
    await t.pumpWidget(
      MaterialApp(navigatorKey: appNavigator, home: const Text('DASH')),
    );
    CarStart.resumeMusic();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 4));
  }

  testWidgets('own player played last: it carries on, even when another '
      'app has a silent session', (t) async {
    await resume(t, {
      'dock_music': 'com.spotify.music',
      'lastPlayer': own,
    }, session: true);
    expect(calls, ['resumePlayer']);
  });

  testWidgets('another app played last: it gets play', (t) async {
    await resume(t, {
      'dock_music': 'builtin:music',
      'lastPlayer': 'com.spotify.music',
    }, session: true);
    expect(calls, ['mediaCommand']);
  });

  testWidgets('no session after a restart: the music app is opened', (t) async {
    await resume(t, {
      'dock_music': 'com.spotify.music',
      'lastPlayer': 'com.spotify.music',
    });
    expect(calls, ['mediaCommand', 'launch', 'mediaCommand']);
  });

  testWidgets('not known who played last: the dock\'s own player', (t) async {
    await resume(t, {'dock_music': 'builtin:music'});
    expect(calls, ['resumePlayer']);
  });

  testWidgets('own player with nothing saved opens its screen', (t) async {
    await resume(t, {'dock_music': 'builtin:music'}, saved: false);
    expect(find.text('MUSIC'), findsOneWidget);
  });

  testWidgets('remembers the app that plays, not a paused one', (t) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    NowPlaying np(String pkg, bool playing) => NowPlaying.fromMap({
      'access': true,
      'active': true,
      'package': pkg,
      'playing': playing,
    });
    CarStart.onNowPlaying(np(own, true));
    CarStart.onNowPlaying(np('com.android.bluetooth', false));
    expect(AppSettings.instance.lastPlayer, own);
  });
}
