import 'dart:async';
import 'dart:convert';

import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/remote_config.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> set(Object v, {bool lock = false, int at = 1}) => {
  'v': v,
  'lock': lock,
  'at': at,
};

Map<String, Object?> tree(Map<String, Object?> settings, {int rev = 1}) => {
  'rev': rev,
  'settings': settings,
};

Future<void> apply(Map<String, Object?> settings) =>
    AppSettings.instance.applyRemote(RemoteValue.parse(tree(settings)));

/// A pretend database: one open stream per address, and the status it got.
class FakeDb {
  final streams = <String, StreamController<List<int>>>{};
  final statuses = <Map<String, Object?>>[];
  final connects = <String>[];

  http.Client client() => MockClient.streaming((req, body) async {
    if (req.method == 'PUT') {
      statuses.add(
        jsonDecode(await body.bytesToString()) as Map<String, Object?>,
      );
      return http.StreamedResponse(const Stream.empty(), 200);
    }
    final part = req.url.path.contains('units') ? 'mine' : 'all';
    connects.add(part);
    final c = streams[part] = StreamController<List<int>>();
    return http.StreamedResponse(c.stream, 200);
  });

  Future<void> send(
    String part,
    String path,
    Object? data, {
    String event = 'put',
  }) async {
    streams[part]!.add(
      utf8.encode(
        'event: $event\ndata: ${jsonEncode({'path': path, 'data': data})}\n\n',
      ),
    );
    await pumpEventQueue();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saved(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
  }

  final tracker = DriveTracker.instance;
  setUp(() => saved({}));
  tearDown(() => tracker.speedKmh = 0);

  group('settings', () {
    test('a sent setting is used once, then is the driver\'s', () async {
      final s = AppSettings.instance;
      await apply({'layout': set('neon')});
      expect(s.layout, HomeLayout.neon);
      s.layout = HomeLayout.halo;
      await apply({'layout': set('neon')});
      expect(s.layout, HomeLayout.halo);
      await apply({'layout': set('neon', at: 2)}); // Sent again.
      expect(s.layout, HomeLayout.neon);
    });

    test('a locked setting holds, and the driver\'s comes back', () async {
      final s = AppSettings.instance;
      s.accentChoice = AccentChoice.pink;
      await apply({'accent': set('blue', lock: true)});
      s.accentChoice = AccentChoice.red;
      expect(s.accentChoice, AccentChoice.blue);
      expect(s.isLocked('accent'), isTrue);
      await apply({});
      expect(s.accentChoice, AccentChoice.pink);
    });

    test('unknown settings and values are ignored', () async {
      final s = AppSettings.instance;
      await apply({
        'layout': set('spaceship', lock: true),
        'childPin': set('1234'),
        'theme': set('night'),
        'miles': 'yes',
        'splashSeconds': set(8),
      });
      expect(s.layout, HomeLayout.classic);
      expect(s.childPin, isEmpty);
      expect(s.theme, ThemeChoice.auto);
      expect(s.splashSeconds, 8);
      expect(RemoteValue.parse('rubbish'), isEmpty);
    });

    test('fewer layouts can be offered', () async {
      final s = AppSettings.instance;
      await apply({
        'offeredLayouts': set(['skyline', 'halo', 'sport']),
      });
      expect(s.layouts, [HomeLayout.halo, HomeLayout.skyline]);
      expect(s.layout, HomeLayout.halo);
      await apply({
        'offeredLayouts': set(['halo']),
        'layout': set('neon', lock: true),
      });
      expect(s.layout, HomeLayout.neon);
      await apply({});
      expect(s.layouts, HomeLayout.available);
    });

    test('a backup holds the driver\'s own choices', () async {
      final s = AppSettings.instance;
      s.accentChoice = AccentChoice.pink;
      await apply({'accent': set('blue', lock: true)});
      s.remoteCache = '{"all":1}';
      final backup = jsonDecode(s.exportJson()) as Map;
      expect(backup['accent'], 'pink');
      expect(backup.keys.where((k) => '$k'.contains('remote')), isEmpty);
    });
  });

  test('changes inside the tree', () {
    Object? t = RemoteStream.putAt(null, [], {
      'a': {'b': 1, 'c': 2},
    });
    t = RemoteStream.putAt(t, ['a', 'b'], null);
    expect(t, {
      'a': {'c': 2},
    });
    t = RemoteStream.putAt(t, ['a', 'c'], null);
    expect(t, isNull);
    expect(RemoteStream.putAt(['x', 'y'], ['1'], 'z'), {'0': 'x', '1': 'z'});
  });

  group('connection', () {
    late FakeDb db;
    late RemoteConfig remote;
    Future<void> begin({Duration parkedFor = Duration.zero}) async {
      db = FakeDb();
      remote = RemoteConfig.forTest(
        url: 'https://db.example',
        client: db.client,
        parkedFor: parkedFor,
      );
      await remote.load();
      await remote.start();
      await pumpEventQueue();
    }

    tearDown(() => remote.stop());

    test('changes arrive live; this car\'s win over all cars\'', () async {
      await begin();
      final s = AppSettings.instance;
      await db.send('all', '/', tree({'layout': set('neon')}, rev: 5));
      await db.send('mine', '/', null);
      expect(s.layout, HomeLayout.neon);
      expect(remote.connected, isTrue);
      await db.send('all', '/', {
        'settings/layout': set('halo', at: 2),
        'rev': 6,
      }, event: 'patch');
      expect(s.layout, HomeLayout.halo);
      await db.send(
        'mine',
        '/',
        tree({'layout': set('skyline', lock: true, at: 3)}, rev: 7),
      );
      expect(s.layout, HomeLayout.skyline);
      expect(db.statuses.last, containsPair('revAll', 6));
      expect(db.statuses.last, containsPair('revMine', 7));
      expect(db.statuses.last, containsPair('layout', 'skyline'));
      // This car's setting is taken away: back to the one for all cars.
      await db.send('mine', '/settings', null);
      expect(s.layout, HomeLayout.halo);
    });

    test('locks hold after a restart without internet', () async {
      await begin();
      await db.send(
        'all',
        '/',
        tree({'theme': set(ThemeChoice.night.index, lock: true)}),
      );
      remote.stop();
      await AppSettings.load();
      expect(AppSettings.instance.theme, ThemeChoice.auto);
      await RemoteConfig.forTest(url: 'https://db.example').load();
      expect(AppSettings.instance.theme, ThemeChoice.night);
    });

    test('a new connection is made when the old one drops', () async {
      await begin();
      db.connects.clear();
      await db.streams['all']!.close();
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      expect(db.connects, ['all']);
      await db.send('all', '/', tree({'layout': set('neon')}));
      expect(AppSettings.instance.layout, HomeLayout.neon);
    });

    test('nothing changes while driving', () async {
      await begin(parkedFor: const Duration(seconds: 1));
      await db.send('mine', '/', null);
      tracker.setObdSpeed(40);
      await db.send('all', '/', tree({'layout': set('neon')}));
      expect(AppSettings.instance.layout, HomeLayout.classic);
      expect(remote.waiting, isTrue);
      expect(db.statuses.where((s) => s['revAll'] == 1), isEmpty);
      tracker.setObdSpeed(0); // Only stopped, not parked yet.
      await pumpEventQueue();
      expect(AppSettings.instance.layout, HomeLayout.classic);
      await Future<void>.delayed(const Duration(milliseconds: 5300));
      expect(AppSettings.instance.layout, HomeLayout.neon);
      expect(remote.waiting, isFalse);
    });

    test('without an address nothing is sent or asked', () async {
      db = FakeDb();
      remote = RemoteConfig.forTest(client: db.client);
      await remote.load();
      await remote.start();
      expect(db.connects, isEmpty);
    });
  });

  testWidgets('the driver is told why a swipe does nothing', (t) async {
    await saved({});
    await apply({'layout': set('neon', lock: true)});
    await t.pumpWidget(
      MaterialApp(navigatorKey: appNavigator, home: const Scaffold()),
    );
    await runGesture(t.element(find.byType(Scaffold)), Swipe.left);
    await t.pump();
    expect(AppSettings.instance.layout, HomeLayout.neon);
    expect(
      find.text('Home layout is set by your administrator'),
      findsOneWidget,
    );
  });

  testWidgets('Settings shows the unit code and the connection', (t) async {
    await saved({});
    final before = RemoteConfig.instance;
    addTearDown(() => RemoteConfig.instance = before);
    RemoteConfig.instance = RemoteConfig.forTest(url: 'https://db.example')
      ..unitCode = '7KQ2M9XT';
    t.view.physicalSize = const Size(3088, 4000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(home: SettingsScreen(section: SettingsSection.app)),
    );
    await t.pump();
    expect(find.text('Waiting for internet'), findsOneWidget);
    expect(find.textContaining('7KQ2-M9XT'), findsOneWidget);
  });
}
