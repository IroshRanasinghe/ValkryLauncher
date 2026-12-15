// Reverse camera: reversing detection, turn side and the camera screen.
import 'package:car_launcher/screens/camera_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/reverse_watch.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

/// A fake camera picture: a car park seen from the bumper.
class _FakeView extends StatelessWidget {
  const _FakeView();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF8A9BA8), Color(0xFF5B656C), Color(0xFF3A3F43)],
        stops: [0, 0.42, 1],
      ),
    ),
  );
}

void main() {
  setUpAll(loadFonts);

  group('reversing', () {
    late ReverseWatch w;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.load();
      w = ReverseWatch.instance..reset();
    });

    test('learns which way is forward from normal driving', () {
      expect(w.learnt, isFalse);
      final t0 = DateTime(2026);
      for (var i = 0; i < 30; i++) {
        // This unit reads forward acceleration as negative gy.
        w.feed(
          {'gy': -0.15},
          speedKmh: 30,
          accelKmhS: 6,
          now: t0.add(Duration(milliseconds: 100 * i)),
        );
      }
      expect(AppSettings.instance.forwardAxisSign, -1);
    });

    test('stopped, then pushed back: reversing; pulling forward ends it', () {
      AppSettings.instance.forwardAxisSign = -1;
      w.feed({'hasAccel': true}, speedKmh: 0);
      var t = DateTime(2026);
      void step(double gy, double speed, [int n = 1]) {
        for (var i = 0; i < n; i++) {
          t = t.add(const Duration(milliseconds: 100));
          w.feed({'gy': gy}, speedKmh: speed, now: t);
        }
      }

      step(0, 0, 12); // stopped
      expect(w.reversing, isFalse);
      step(0.12, 1, 10); // gy positive = pushed backwards on this unit
      expect(w.reversing, isTrue);
      step(0, 3, 10);
      expect(w.reversing, isTrue);
      step(-0.15, 2, 10); // pulls forward
      expect(w.reversing, isFalse);
    });

    test('braking to a stop is not reversing', () {
      AppSettings.instance.forwardAxisSign = 1;
      var t = DateTime(2026);
      for (var i = 0; i < 20; i++) {
        t = t.add(const Duration(milliseconds: 100));
        // Braking: negative forward acceleration while still moving fast.
        w.feed({'gy': -0.3}, speedKmh: 40 - i * 1.5, now: t);
      }
      expect(w.reversing, isFalse);
    });

    test('turn side and beeps', () {
      expect(turnSide(0.1), 1);
      expect(turnSide(-0.1), -1);
      expect(turnSide(0.005), 0);
      expect(beepInterval(0), isNull);
      expect(
        beepInterval(2)!.inMilliseconds,
        greaterThan(beepInterval(6)!.inMilliseconds),
      );
    });
  });

  testWidgets('camera with straight lines', (t) async {
    await shoot(
      t,
      'camera_straight',
      prefs: {},
      before: () async {
        ReverseWatch.instance
          ..reset()
          ..curvature = 0;
      },
      screen: const CameraScreen(previewForTest: _FakeView()),
    );
  });

  testWidgets('camera turning left', (t) async {
    await shoot(
      t,
      'camera_turning',
      prefs: {},
      before: () async {
        ReverseWatch.instance
          ..reset()
          ..curvature = 0.14
          ..reversing = true;
      },
      screen: const CameraScreen(previewForTest: _FakeView()),
    );
    ReverseWatch.instance.reset();
  });

  testWidgets('camera settings', (t) async {
    await shoot(
      t,
      'settings_camera',
      prefs: {},
      screen: const SettingsScreen(section: SettingsSection.camera),
    );
  });
}
