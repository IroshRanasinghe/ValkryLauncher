// The car on screen switches its lamps with the real headlights.
import 'package:car_launcher/services/headlights.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_lamps.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);
  tearDown(Headlights.instance.reset);

  String? signal;
  void mockSignal(WidgetTester t) =>
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/sense'),
        (c) async => c.method == 'signal' ? signal : null,
      );

  bool lit(WidgetTester t) => find
      .descendant(
        of: find.byType(CarLamps).first,
        matching: find.byType(CustomPaint),
      )
      .evaluate()
      .isNotEmpty;

  const learnt = {
    'lightSignal': ['system:ill', '1', '0'],
  };

  testWidgets('lamps go on, off, and off when unknown', (t) async {
    SharedPreferences.setMockInitialValues({
      'flutter.carPhoto': 'red',
      'flutter.lightSignal': ['system:ill', '1', '0'],
    });
    await AppSettings.load();
    mockSignal(t);
    await t.pumpWidget(
      const MaterialApp(
        home: Center(child: CarView(color: Colors.red, night: true)),
      ),
    );
    expect(lit(t), false);
    for (final (value, on) in [
      ('1', true),
      ('0', false),
      ('1', true),
      (null, false),
    ]) {
      signal = value;
      await Headlights.instance.read();
      await t.pumpAndSettle();
      expect(lit(t), on, reason: 'signal $value');
    }
  });

  for (final (name, on, night, paint, side) in [
    ('off', false, true, 'red', 0),
    ('on', true, true, 'red', 0),
    ('on_left', true, true, 'red', 180),
    ('on_front', true, true, 'grey', 90),
    ('on_rear', true, true, 'grey', 270),
    ('on_day', true, false, 'blue', 0),
  ]) {
    testWidgets('home, lights $name', (t) async {
      signal = on ? '1' : '0';
      mockSignal(t);
      await shoot(
        t,
        'home_lights_$name',
        night: night,
        prefs: {'carPhoto': paint, 'carAngle': side, ...learnt},
        before: () async {
          await Headlights.instance.read();
        },
      );
      expect(t.takeException(), isNull);
    });
  }
}
