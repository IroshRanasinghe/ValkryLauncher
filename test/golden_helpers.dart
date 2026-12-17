// Shared setup for the golden (screenshot) tests.
import 'dart:async';
import 'dart:io';

import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/map_tiles.dart';
import 'package:car_launcher/services/place_names.dart';
import 'package:car_launcher/services/route_store.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/weather_service.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:car_launcher/widgets/dash_card.dart';
import 'package:car_launcher/widgets/live_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// These tests are screenshot generators: the screens show the live clock,
/// so instead of comparing pixels each run simply rewrites test/goldens/.
class _AlwaysWrite extends LocalFileComparator {
  _AlwaysWrite(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    await update(golden, imageBytes);
    return true;
  }
}

Future<void> loadFonts() async {
  HomeLayout.allowHidden = true;
  LiveMap.loadTiles = false;
  MapTiles.online = false;
  PlaceNames.online = false;
  RouteStore.memory ??= {};
  CarStage.animate = false;
  final current = goldenFileComparator;
  if (current is LocalFileComparator && current is! _AlwaysWrite) {
    goldenFileComparator = _AlwaysWrite(
      current.basedir.resolve('golden_helpers.dart'),
    );
  }
  final dir =
      '${Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/develop/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  Future<ByteData> f(String name) async =>
      ByteData.sublistView(await File('$dir/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final w in [
    'Regular',
    'Medium',
    'Bold',
    'Black',
    'Light',
    'Italic',
    'BoldItalic',
    'BlackItalic',
  ]) {
    roboto.addFont(f('Roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(f('MaterialIcons-Regular.otf'))).load();
}

/// Set by a test that mocks the calls stream itself.
bool _callsMocked = false;
void markCallsMocked() => _callsMocked = true;

void _mockPlatform({required bool navigating, List<Object> apps = const []}) {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('car_launcher/system'), (
    call,
  ) async {
    return switch (call.method) {
      'getApps' => apps,
      'isDefaultHome' || 'hasNotificationAccess' => true,
      'consumeCarStart' => false,
      _ => null,
    };
  });
  for (final ch in [
    'flutter.baseflow.com/geolocator',
    'flutter.baseflow.com/geolocator_android',
  ]) {
    m.setMockMethodCallHandler(MethodChannel(ch), (call) async {
      return switch (call.method) {
        'checkPermission' => 3,
        'isLocationServiceEnabled' => true,
        _ => null,
      };
    });
  }
  m.setMockStreamHandler(
    const EventChannel('car_launcher/media'),
    MockStreamHandler.inline(
      onListen: (_, sink) => sink.success({
        'access': true,
        'active': true,
        'title': 'Night Drive',
        'artist': 'Synthwave FM',
        'playing': false,
        'position': 62000,
        'duration': 215000,
      }),
    ),
  );
  for (final ch in [
    'car_launcher/sensors',
    'car_launcher/messages',
    'car_launcher/car',
  ]) {
    m.setMockStreamHandler(
      EventChannel(ch),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  }
  m.setMockMethodCallHandler(
    const MethodChannel('car_launcher/extra'),
    (call) async => null,
  );
  m.setMockMethodCallHandler(const MethodChannel('car_launcher/more'), (
    call,
  ) async {
    return switch (call.method) {
      'quickState' => {
        'wifi': true,
        'bluetooth': true,
        'dnd': false,
        'volume': 9,
        'maxVolume': 15,
        'brightness': 180,
        'canWrite': true,
      },
      'callLog' => [
        {
          'name': 'Amma',
          'number': '0771234567',
          'type': 1,
          'date': 1764900000000,
        },
        {
          'name': null,
          'number': '0112345678',
          'type': 3,
          'date': 1764890000000,
        },
        {
          'name': 'Kasun',
          'number': '0719876543',
          'type': 2,
          'date': 1764800000000,
        },
      ],
      _ => null,
    };
  });
  if (!_callsMocked) {
    m.setMockStreamHandler(
      const EventChannel('car_launcher/calls'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  }
  m.setMockStreamHandler(
    const EventChannel('car_launcher/nav'),
    MockStreamHandler.inline(
      onListen: (_, sink) => sink.success(
        navigating
            ? {
                'package': 'com.google.android.apps.maps',
                'title': '300 m',
                'text': 'Turn left onto Galle Road',
                'sub': '12 min · 5.1 km · 7:05 PM',
              }
            : {'active': false},
      ),
    ),
  );
}

Future<void> shoot(
  WidgetTester tester,
  String name, {
  required Map<String, Object> prefs,
  bool night = true,
  bool navigating = false,
  Widget? screen,
  Future<void> Function()? before,
  FutureOr<void> Function()? check,
  String? settingsSection,
  List<Object> apps = const [],
  Size? size,
}) async {
  SharedPreferences.setMockInitialValues({
    'flutter.setupSeen': true,
    'flutter.setupPillHidden': true,
    ...prefs.map((k, v) => MapEntry('flutter.$k', v)),
  });
  await AppSettings.load();
  _mockPlatform(navigating: navigating, apps: apps);

  final d = DriveTracker.instance
    ..speedKmh = 63
    ..tripKm = 12.4
    ..driveTime = const Duration(minutes: 18)
    ..headingDeg = 40
    ..accelKmhS = 2;
  d.overLimit = false;
  WeatherService.instance
    ..temp = 29
    ..high = 31
    ..low = 24
    ..code = 3
    ..hours = [
      for (final (i, (temp, code)) in const [
        (29.0, 3),
        (28.0, 3),
        (27.0, 61),
        (26.0, 61),
        (26.0, 0),
      ].indexed)
        HourWeather(
          DateTime.now()
              .copyWith(minute: 0, second: 0, millisecond: 0, microsecond: 0)
              .add(Duration(hours: i)),
          temp,
          code,
        ),
    ];

  if (before != null) await before();

  tester.view.physicalSize = size ?? const Size(3088, 1440);
  tester.view.devicePixelRatio = size == null ? 3 : 1;
  ThemeData theme(Brightness b) => ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: b,
      primary: accent,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(night ? Brightness.dark : Brightness.light),
      home: screen ?? HomeScreen(night: night),
    ),
  );
  // Let images decode and animations settle.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(seconds: 1));
  }
  if (settingsSection != null) {
    await tester.tap(find.text(settingsSection));
    await tester.pump(const Duration(seconds: 1));
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
  await check?.call();
  await tester.pumpWidget(const SizedBox()); // stop timers
}
