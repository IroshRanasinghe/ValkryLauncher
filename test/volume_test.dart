import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/volume.dart';
import 'package:car_launcher/widgets/volume_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('two fingers', () {
    const a = Offset(400, 300), b = Offset(500, 300);

    test('one finger is never a two-finger move', () {
      final f = TwoFingers()..down(1, a);
      expect(f.move(1, a.translate(0, -200)), 0);
      expect(f.up(1), TwoFingerTrack.none);
      expect(f.used, isFalse);
    });

    test('up raises the volume a step at a time, down lowers it', () {
      final f = TwoFingers()
        ..down(1, a)
        ..down(2, b);
      expect(f.used, isTrue);
      var total = 0;
      for (var y = 0.0; y <= 120; y += 10) {
        total += f.move(1, a.translate(0, -y));
        total += f.move(2, b.translate(0, -y));
      }
      expect(total, (120 / TwoFingers.stepDistance).floor());
      // Back down past where they started.
      for (var y = 120.0; y >= -80; y -= 10) {
        total += f.move(1, a.translate(0, -y));
        total += f.move(2, b.translate(0, -y));
      }
      expect(total, -(80 / TwoFingers.stepDistance).floor());
      expect(f.up(1), TwoFingerTrack.none);
    });

    TwoFingerTrack swipe(double dx, {double dy = 0}) {
      final f = TwoFingers()
        ..down(1, a)
        ..down(2, b);
      var volume = 0;
      for (var i = 1; i <= 10; i++) {
        volume += f.move(1, a.translate(dx * i / 10, dy * i / 10));
        volume += f.move(2, b.translate(dx * i / 10, dy * i / 10));
      }
      expect(volume, 0, reason: 'sideways moves leave the volume alone');
      final track = f.up(1);
      expect(f.up(2), TwoFingerTrack.none, reason: 'only once');
      return track;
    }

    test('right is next, left is previous', () {
      expect(swipe(200), TwoFingerTrack.next);
      expect(swipe(-200), TwoFingerTrack.previous);
      expect(swipe(200, dy: 40), TwoFingerTrack.next);
    });

    test('a short move sideways does nothing', () {
      expect(swipe(TwoFingers.trackDistance - 20), TwoFingerTrack.none);
    });

    test('three fingers do nothing', () {
      final f = TwoFingers()
        ..down(1, a)
        ..down(2, b)
        ..down(3, b.translate(100, 0));
      expect(f.move(1, a.translate(0, -200)), 0);
      expect(f.up(3), TwoFingerTrack.none);
    });

    test('the next one-finger touch is a swipe again', () {
      final f = TwoFingers()
        ..down(1, a)
        ..down(2, b)
        ..up(1)
        ..up(2);
      expect(f.used, isTrue, reason: 'the swipe ending now is not one');
      f.down(3, a);
      expect(f.used, isFalse);
    });
  });

  test('mute and back', () {
    expect(VolumeControl.muteTarget(9, 15, null), 0);
    expect(VolumeControl.muteTarget(0, 15, 9), 9);
    expect(VolumeControl.muteTarget(0, 15, null), 5);
    expect(VolumeControl.muteTarget(0, 15, 0), 1);
  });

  group('with the app', () {
    var volume = 6;
    final media = <String>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.load();
      volume = 6;
      media.clear();
      VolumeControl.hide();
      final m =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final ch in ['extra', 'system']) {
        m.setMockMethodCallHandler(MethodChannel('car_launcher/$ch'), (
          c,
        ) async {
          switch (c.method) {
            case 'volume':
              return {'value': volume, 'max': 15};
            case 'setVolume':
              volume = (c.arguments as Map)['value'] as int;
              return null;
            case 'mediaCommand':
              media.add((c.arguments as Map)['command'] as String);
              return true;
          }
          return null;
        });
      }
    });

    test('steps stay within the range and show the pop-up', () async {
      await VolumeControl.change(20);
      expect(volume, 15);
      expect(VolumeControl.level.value, (15, 15));
      expect(VolumeControl.shown.value, isTrue);
      await VolumeControl.change(-40);
      expect(volume, 0);
    });

    test('two-finger actions follow the switches', () async {
      TwoFingerActions.volume(2);
      TwoFingerActions.track(TwoFingerTrack.next);
      await pumpEventQueue();
      expect(volume, 8);
      expect(media, ['next']);

      AppSettings.instance
        ..twoFingerVolume = false
        ..twoFingerMusic = false;
      TwoFingerActions.volume(2);
      TwoFingerActions.track(TwoFingerTrack.previous);
      await pumpEventQueue();
      expect(volume, 8);
      expect(media, ['next']);
    });

    testWidgets('the pop-up shows the level and goes away by itself', (
      t,
    ) async {
      VolumeControl.level.value = (6, 15);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: VolumePopup())),
        ),
      );
      expect(VolumeControl.shown.value, isFalse);

      VolumeControl.show();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('40'), findsOneWidget);

      // Mute from the pop-up.
      await t.tap(find.byIcon(Icons.volume_mute_rounded));
      await t.pump();
      expect(volume, 0);
      expect(find.text('0'), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_rounded), findsWidgets);

      await t.pump(VolumePopup.stay);
      expect(VolumeControl.shown.value, isFalse);
      await t.pumpAndSettle();
    });

    testWidgets('the ring shows mute', (t) async {
      VolumeControl.level.value = (5, 15);
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: VolumeRing())));
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      VolumeControl.level.value = (0, 15);
      await t.pump();
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    });
  });
}
