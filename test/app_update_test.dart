import 'dart:convert';

import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/app_update.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'golden_helpers.dart';

const app = InstalledApp(
  versionName: '1.0.1',
  build: 2,
  abis: ['arm64-v8a', 'armeabi-v7a'],
  canInstall: true,
  folder: '/tmp',
);

String manifest(int build) => jsonEncode({
  'versionName': '1.0.$build',
  'build': build,
  'notes': 'Faster maps',
  'apks': {
    'arm64-v8a': 'car_launcher-arm64.apk',
    'armeabi-v7a': 'car_launcher-arm32.apk',
    'universal': 'car_launcher-universal.apk',
  },
});

void main() {
  setUpAll(loadFonts);
  final link = 'https://example.com/releases/latest/download/update.json';

  test('a newer build is offered, with the APK for this unit', () async {
    final c = MockClient((_) async => http.Response(manifest(3), 200));
    final u = await AppUpdate.check(link, app: app, client: c);
    expect(u, isNotNull);
    expect(u!.versionName, '1.0.3');
    expect(
      u.apkUrl.toString(),
      'https://example.com/releases/latest/download/car_launcher-arm64.apk',
    );
    expect(u.notes, 'Faster maps');
  });

  test('the same or an older build means up to date', () async {
    for (final b in [1, 2]) {
      final c = MockClient((_) async => http.Response(manifest(b), 200));
      expect(await AppUpdate.check(link, app: app, client: c), isNull);
    }
  });

  test('a 32-bit unit gets the 32-bit APK; others the universal one', () {
    final body = manifest(3);
    final from = Uri.parse(link);
    expect(
      AvailableUpdate.parse(body, from, ['armeabi-v7a'])!.apkUrl.path,
      endsWith('arm32.apk'),
    );
    expect(
      AvailableUpdate.parse(body, from, ['x86_64'])!.apkUrl.path,
      endsWith('universal.apk'),
    );
  });

  test('a broken link or file is an error, not "up to date"', () async {
    final notFound = MockClient((_) async => http.Response('nope', 404));
    expect(
      AppUpdate.check(link, app: app, client: notFound),
      throwsA(anything),
    );
    final notJson = MockClient((_) async => http.Response('{"x":1}', 200));
    expect(AppUpdate.check(link, app: app, client: notJson), throwsA(anything));
  });

  testWidgets('Settings → App shows the Updates group', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/update'),
      (call) async => call.method == 'info'
          ? {
              'versionName': '1.0.1',
              'versionCode': 2002,
              'abis': ['arm64-v8a'],
              'canInstall': false,
              'folder': '/tmp',
            }
          : null,
    );
    await shoot(
      t,
      'settings_app_updates',
      prefs: {'carPhoto': 'grey'},
      screen: const SettingsScreen(section: SettingsSection.app),
    );
  });
}
