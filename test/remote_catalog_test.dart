import 'dart:convert';
import 'dart:io';

import 'package:car_launcher/services/remote_catalog.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final file = File('admin/public/catalog.json');
  final json = '${const JsonEncoder.withIndent(' ').convert(catalogJson())}\n';

  test('the website has the same settings as the launcher', () {
    if (Platform.environment['UPDATE_CATALOG'] == '1') {
      file.writeAsStringSync(json);
    }
    expect(
      file.readAsStringSync(),
      json,
      reason:
          'Run: UPDATE_CATALOG=1 flutter test test/remote_catalog_test.dart',
    );
  });

  test('nothing private is in the catalog', () {
    for (final key in remoteSettings.keys) {
      expect(
        key,
        isNot(
          matches(
            RegExp(
              'address|plate|pin|name|obd|tpms|paper|favourites|path|url',
              caseSensitive: false,
            ),
          ),
        ),
      );
    }
  });

  // A wrong type or name would be ignored without a word.
  test('every value is one the settings can read back', () async {
    for (final s in remoteSettings.values) {
      for (final v in s.options.keys) {
        SharedPreferences.setMockInitialValues({s.key: v});
        await AppSettings.load();
        expect(_read(s.key), v, reason: s.key);
      }
    }
  });

  test('numbers match whichever way JSON writes them', () {
    final hours = remoteSettings['breakHours']!;
    expect(hours.accept(2), isA<double>());
    expect(hours.accept(1.5), 1.5);
    expect(hours.accept(7), isNull);
    expect(hours.accept('2'), isNull);
    expect(remoteSettings['miles']!.accept(1), isNull);
  });
}

/// What the launcher itself sees.
Object _read(String key) {
  final s = AppSettings.instance;
  return switch (key) {
    'layout' => s.layout.name,
    'theme' => s.theme.index,
    'accent' => s.accentChoice.name,
    'mapStyle' => s.mapStyle.name,
    'flatCards' => s.flatCards,
    'homeCarData' => s.homeCarData,
    'speedColors' => s.speedColors,
    'fullScreen' => s.fullScreen,
    'screensaverMinutes' => s.screensaverMinutes,
    'turningWheels' => s.turningWheels,
    'bodyMovement' => s.bodyMovement,
    'suspension' => s.suspension.name,
    'nightRoad' => s.nightRoad,
    'startSplash' => s.startSplash,
    'splashStyle' => s.splashStyle.name,
    'splashSeconds' => s.splashSeconds,
    'startMusic' => s.startMusic,
    'startRadio' => s.startRadio,
    'startNav' => s.startNav,
    'startEndHome' => s.startEndHome,
    'volumeButton' => s.volumeButton,
    'twoFingerVolume' => s.twoFingerVolume,
    'twoFingerMusic' => s.twoFingerMusic,
    'ownVolumePopup' => s.ownVolumePopup,
    'swipe_up' => s.gesture(Swipe.up).name,
    'swipe_down' => s.gesture(Swipe.down).name,
    'swipe_left' => s.gesture(Swipe.left).name,
    'swipe_right' => s.gesture(Swipe.right).name,
    'miles' => s.miles,
    'roadLimits' => s.roadLimits,
    'limitMargin' => s.limitMargin,
    'speedLimit' => s.speedLimit,
    'resetTripOnStart' => s.resetTripOnStart,
    'breakHours' => s.breakHours,
    'lightsReminder' => s.lightsReminder,
    'driveScoreTips' => s.driveScoreTips,
    'lowFuelKm' => s.lowFuelKm,
    'messagePopups' => s.messagePopups,
    'messageRead' => s.messageRead,
    'speedVolume' => s.speedVolume,
    'autoBrightness' => s.autoBrightness,
    'dayBrightness' => s.dayBrightness,
    'nightBrightness' => s.nightBrightness,
    'floatingSpeed' => s.floatingSpeed,
    'floatingSize' => s.floatingSize,
    'autoCamera' => s.autoCamera,
    'cameraHoldSec' => s.cameraHoldSec,
    'guideLines' => s.guideLines,
    'bendingLines' => s.bendingLines,
    'reverseBeeps' => s.reverseBeeps,
    'reverseMusic' => s.reverseMusic.name,
    _ => throw StateError('Add $key here'),
  };
}
