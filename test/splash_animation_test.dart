// The welcome screen's animation plays at its own pace, even on head units
// that turn Android's animations off.
import 'package:car_launcher/screens/splash_gauge.dart';
import 'package:car_launcher/screens/start_splash.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<double> progressAfter(WidgetTester t, int ms) async {
    SharedPreferences.setMockInitialValues({'splashStyle': 'ignition'});
    await AppSettings.load();
    await t.pumpWidget(const MaterialApp(home: StartSplash(seconds: 5)));
    for (var i = 0; i < ms; i += 100) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final v = t.widget<SplashGauge>(find.byType(SplashGauge)).animation.value;
    await t.pumpWidget(const SizedBox());
    return v;
  }

  testWidgets('plays over its whole time', (t) async {
    expect(await progressAfter(t, 1000), closeTo(0.2, 0.05));
  });

  testWidgets('still plays when the unit turns animations off', (t) async {
    // What Flutter is told when Android's transition animation scale is 0,
    // as many head units ship.
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    expect(await progressAfter(t, 1000), closeTo(0.2, 0.05));
  });
}
