// mph, playlists, most played, child lock, Wi-Fi adapter, problem reports
// and nearby places.
import 'dart:convert';

import 'package:car_launcher/screens/car_link_page.dart';
import 'package:car_launcher/screens/equalizer_panel.dart';
import 'package:car_launcher/screens/media_screen.dart';
import 'package:car_launcher/screens/nearby_screen.dart';
import 'package:car_launcher/screens/problem_report_screen.dart';
import 'package:car_launcher/screens/quick_panel.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/child_lock.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/extra_bridge.dart';
import 'package:car_launcher/services/nearby.dart';
import 'package:car_launcher/services/playlists.dart';
import 'package:car_launcher/services/problem_log.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/units.dart';
import 'package:car_launcher/widgets/child_lock_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

Future<void> load([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  await AppSettings.load();
}

Map<String, Object> song(int i, {String folder = 'Sinhala'}) => {
  'id': 'v:$i',
  'title': 'Song $i',
  'artist': 'Artist $i',
  'album': 'Album',
  'duration': 200000 + i * 1000,
  'uri': 'content://media/$i',
  'folder': folder,
  'volume': 'usb',
};

Position at(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime.now(),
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

  void mockExtra(WidgetTester t, Object? Function(MethodCall) f) =>
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/extra'),
        (c) async => f(c),
      );

  group('units', () {
    test('km/h stays as it was', () async {
      await load();
      expect(Units.speed(63.4), '63 km/h');
      expect(Units.distance(12.4), '12.4 km');
      expect(Units.toKm(85000), 85000);
      expect(Units.dialMax(180), 180);
    });

    test('mph converts what is shown and what is typed', () async {
      await load({'miles': true});
      expect(Units.speed(100), '62 mph');
      expect(Units.distance(16.09344), '10.0 mi');
      expect(Units.longDistance(160934.4), '100,000 mi');
      expect(Units.toKm(100), closeTo(160.93, 0.01));
      expect(Units.economy(16.09344), '10.0 mi/L');
      expect(Units.perDistance(10), closeTo(16.09, 0.01));
      expect(Units.dialMax(180), 120);
    });

    test('every mph choice reads back as the same round number', () async {
      await load({'miles': true});
      const mph = [0, 20, 30, 40, 50, 60, 70, 80];
      final kept = Units.choices(const [], mph, 0);
      expect([for (final k in kept) Units.show(k).round()], mph);
    });

    test('a value from the other unit stays in the list', () async {
      await load({'miles': true});
      expect(Units.choices(const [60], const [30, 40], 60), [48, 60, 64]);
    });
  });

  group('music lists', () {
    final lib = [for (var i = 0; i < 4; i++) Track.fromMap(song(i))];

    test(
      'playlists keep order, skip doubles, survive a missing drive',
      () async {
        await load();
        expect(Playlists.create('Trip'), true);
        expect(Playlists.create('Trip'), false);
        expect(Playlists.add('Trip', [lib[2], lib[0]]), 2);
        expect(Playlists.add('Trip', [lib[0], lib[1]]), 1);
        final p = Playlists.find('Trip')!;
        expect(
          [for (final t in p.tracks(lib)) t.title],
          ['Song 2', 'Song 0', 'Song 1'],
        );
        expect(p.tracks([lib[1]]).length, 1);
        expect(p.songs.length, 3);
        Playlists.remove('Trip', lib[0]);
        expect(Playlists.rename('Trip', 'Night'), true);
        expect(Playlists.find('Night')!.songs.length, 2);
        Playlists.delete('Night');
        expect(Playlists.all, isEmpty);
      },
    );

    test('a new Android id does not lose the song', () {
      final again = Track.fromMap({...song(1), 'uri': 'content://media/99'});
      expect(again.key, lib[1].key);
    });

    test('most played: best first, never-played left out', () {
      final top = mostPlayed(lib, {lib[1].key: 2, lib[3].key: 7});
      expect([for (final t in top) t.title], ['Song 3', 'Song 1']);
    });

    testWidgets('add a song to a new playlist, then play it', (t) async {
      await shootMusic(t, mockExtra);
    });
  });

  group('child lock', () {
    var taps = 0;
    Future<void> show(WidgetTester t, Map<String, Object> prefs) async {
      await load(prefs);
      taps = 0;
      ChildLock.instance.lock();
      await t.pumpWidget(
        MaterialApp(
          builder: (_, child) => Stack(
            children: [
              ?child,
              const Positioned.fill(child: ChildLockOverlay()),
            ],
          ),
          home: Center(
            child: ElevatedButton(
              onPressed: () => taps++,
              child: const Text('GO'),
            ),
          ),
        ),
      );
      addTearDown(ChildLock.instance.unlock);
    }

    Future<void> hold(WidgetTester t, Duration d) async {
      final g = await t.startGesture(
        t.getCenter(find.textContaining('hold to unlock')),
      );
      await t.pump();
      await t.pump(d);
      await g.up();
      await t.pump();
    }

    testWidgets('blocks taps; a long hold unlocks, a short one not', (t) async {
      await show(t, {});
      await t.tap(find.text('GO'), warnIfMissed: false);
      expect(taps, 0);
      await hold(t, const Duration(milliseconds: 900));
      expect(ChildLock.instance.value, true);
      await hold(t, const Duration(milliseconds: 2100));
      expect(ChildLock.instance.value, false);
      await t.tap(find.text('GO'));
      expect(taps, 1);
    });

    testWidgets('asks for the PIN', (t) async {
      await show(t, {'childPin': '2580'});
      await hold(t, const Duration(milliseconds: 2100));
      for (final d in ['1', '1', '1', '1']) {
        await t.tap(find.text(d));
        await t.pump();
      }
      expect(find.text('Wrong PIN, try again'), findsOneWidget);
      for (final d in ['2', '5', '8', '0']) {
        await t.tap(find.text(d));
        await t.pump();
      }
      expect(ChildLock.instance.value, false);
    });

    test('Back is swallowed only while locked', () async {
      ChildLock.instance.lock();
      expect(await ChildLock.instance.didPopRoute(), true);
      ChildLock.instance.unlock();
      expect(await ChildLock.instance.didPopRoute(), false);
    });

    test('the PIN is not in a backup', () async {
      await load({'childPin': '2580'});
      expect(AppSettings.instance.exportJson(), isNot(contains('2580')));
    });
  });

  group('Wi-Fi adapter', () {
    test('address as typed', () {
      expect(parseObdHost('192.168.0.10'), '192.168.0.10:35000');
      expect(parseObdHost(' 10.0.0.1:23 '), '10.0.0.1:23');
      expect(parseObdHost('10.0.0.1:99999'), null);
      expect(parseObdHost('http://x'), null);
      expect(parseObdHost(''), null);
    });

    testWidgets('connects over tcp without asking for Bluetooth', (t) async {
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/system'),
        (c) async {
          calls.add(c);
          return true;
        },
      );
      await load({'carLinkSource': 'obd', 'obdWifi': true});
      await CarLink.instance.restart();
      expect(calls.map((c) => c.method), isNot(contains('btPermission')));
      final c = calls.singleWhere((c) => c.method == 'carLinkConnect');
      expect((c.arguments as Map)['address'], 'tcp:192.168.0.10:35000');
    });
  });

  group('problem reports', () {
    test('places and web-address details are taken out', () {
      final s = scrubProblem(
        'Failed https://api.x.com/v1?lat=6.9271&lon=79.8612 at 6.927079, '
        '79.861243 line 12.5 (package:a/b.dart:10:5)',
      );
      expect(s, isNot(contains('6.92')));
      expect(s, isNot(contains('79.86')));
      expect(s, contains('https://api.x.com/v1'));
      expect(s, contains('package:a/b.dart:10:5'));
    });

    testWidgets('report holds the words, the unit and the problems', (t) async {
      await load();
      mockExtra(
        t,
        (c) => switch (c.method) {
          'deviceInfo' => {'app': '1.0.2 (3)', 'device': 'ACME Unit'},
          'problems' => [
            {'time': 0, 'kind': 'Crash', 'text': 'Boom', 'count': 3},
          ],
          _ => null,
        },
      );
      final r = await ProblemLog.report('It froze');
      for (final part in ['It froze', 'ACME Unit', '1.0.2 (3)', 'Crash ×3']) {
        expect(r, contains(part));
      }
    });
  });

  group('nearby', () {
    String answer(int n) => jsonEncode({
      'elements': [
        for (var i = n; i > 0; i--)
          {
            'type': 'node',
            'lat': 6.9 + i * 0.01,
            'lon': 79.86,
            'tags': {'name': 'Shed $i', 'brand': 'Ceypetco'},
          },
        {
          'type': 'way',
          'center': {'lat': 6.901, 'lon': 79.86},
          'tags': {'amenity': 'fuel'},
        },
      ],
    });

    test('nearest first; areas and nameless places count too', () {
      final p = parsePlaces(answer(2), PlaceKind.fuel, 6.9, 79.86);
      expect([for (final x in p) x.name], ['Fuel', 'Shed 1', 'Shed 2']);
      expect(p[1].detail, 'Ceypetco');
      expect(p[1].meters, closeTo(1113, 10));
    });

    test('looks further out when there is little nearby', () async {
      final asked = <String>[];
      final client = MockClient((r) async {
        asked.add(r.bodyFields['data']!);
        return http.Response(answer(asked.length == 1 ? 1 : 6), 200);
      });
      final p = await findNearby(PlaceKind.fuel, 6.9, 79.86, client: client);
      expect(asked.length, 2);
      expect(asked.last, contains('around:10000'));
      expect(p.length, 7);
    });

    test('a busy server is an error, not "none"', () {
      final client = MockClient((_) async => http.Response('', 429));
      expect(
        findNearby(PlaceKind.fuel, 6.9, 79.86, client: client),
        throwsException,
      );
    });
  });

  // ---- Pictures, looked at by eye -----------------------------------------

  for (final layout in ['classic', 'halo', 'sport', 'twinDials', 'ribbon']) {
    testWidgets('mph on $layout', (t) async {
      await shoot(
        t,
        'mph_$layout',
        prefs: {'layout': layout, 'miles': true, 'speedLimit': 48},
      );
    });
  }

  testWidgets('screens', (t) async {
    NearbyScreen.find = (k, a, b) async => parsePlaces(
      jsonEncode({
        'elements': [
          for (var i = 1; i < 9; i++)
            {
              'lat': 6.9 + i * 0.004,
              'lon': 79.86,
              'tags': {'name': 'Filling station $i', 'brand': 'Ceypetco'},
            },
        ],
      }),
      k,
      a,
      b,
    );
    DriveTracker.instance.lastPosition = at(6.9, 79.86);
    await shoot(t, 'nearby', prefs: {}, screen: const NearbyScreen());
    DriveTracker.instance.lastPosition = null;
    await shoot(
      t,
      'problem_report',
      prefs: {},
      screen: const ProblemReportScreen(),
    );
    await shoot(
      t,
      'equaliser_bars',
      prefs: {},
      screen: const Scaffold(
        body: SingleChildScrollView(child: EqualizerPanel()),
      ),
    );
    await shoot(
      t,
      'obd_wifi',
      prefs: {'carLinkSource': 'obd', 'obdWifi': true},
      screen: const Scaffold(body: SingleChildScrollView(child: CarLinkPage())),
    );
    await shoot(
      t,
      'quick_panel_lock',
      prefs: {},
      screen: const Scaffold(body: QuickPanel()),
    );
    await shoot(
      t,
      'settings_app',
      prefs: {},
      screen: const SettingsScreen(section: SettingsSection.app),
    );
    await shoot(
      t,
      'child_lock',
      prefs: {},
      screen: Stack(
        children: [
          const SettingsScreen(),
          const Positioned.fill(child: ChildLockOverlay()),
        ],
      ),
      before: () async => ChildLock.instance.lock(),
    );
    ChildLock.instance.unlock();
  });
}

Future<void> shootMusic(
  WidgetTester t,
  void Function(WidgetTester, Object? Function(MethodCall)) mockExtra,
) async {
  await load();
  final played = <List<String>>[];
  final lib = [
    for (var i = 0; i < 6; i++) song(i, folder: i < 3 ? 'Sinhala' : 'English'),
  ];
  mockExtra(t, (c) {
    if (c.method == 'playQueue') {
      played.add([
        for (final q in (c.arguments as Map)['queue'] as List)
          (q as Map)['key'] as String,
      ]);
    }
    return switch (c.method) {
      'hasMusicPermission' => true,
      'musicLibrary' => lib,
      'playCounts' => {Track.fromMap(lib[4]).key: 9},
      _ => null,
    };
  });
  t.binding.defaultBinaryMessenger.setMockStreamHandler(
    const EventChannel('car_launcher/media'),
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
  t.view.physicalSize = const Size(3088, 1440);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: const MediaScreen(),
    ),
  );
  await t.pumpAndSettle();

  await t.tap(find.byIcon(Icons.more_vert).at(2)); // Song 1's own menu
  await t.pumpAndSettle();
  await t.tap(find.text('Add to a playlist'));
  await t.pumpAndSettle();
  await t.tap(find.text('New playlist').last);
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).last, 'Long drives');
  await t.tap(find.text('Save'));
  await t.pumpAndSettle();
  expect(Playlists.find('Long drives')!.songs, [Track.fromMap(lib[1]).key]);

  await t.tap(find.text('Long drives'));
  await t.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/playlist.png'),
  );
  await t.tap(find.text('Song 1'));
  expect(played.single, [Track.fromMap(lib[1]).key]);

  await t.tap(find.text('Most played'));
  await t.pumpAndSettle();
  expect(find.textContaining('9 plays'), findsOneWidget);
  expect(find.text('Song 1'), findsNothing);
  await t.pumpWidget(const SizedBox());
}
