// Setup wizard: the headlight step and skipped steps.
import 'package:car_launcher/screens/setup_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/setup_status.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  /// Opens setup; every other step is done unless [prefs] say otherwise.
  Future<void> open(
    WidgetTester t, {
    Map<String, Object> prefs = const {'setupCarDone': true},
    required bool follows,
  }) async {
    var n = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/sense'),
      (c) async => c.method == 'signals'
          ? {'night:mode': follows ? '${n++ % 2}' : '0'}
          : null,
    );
    // Sets up the settings and platform mocks, then leaves an empty screen.
    await shoot(
      t,
      'setup_headlights',
      prefs: prefs,
      screen: const SetupScreen(),
    );
    await t.pumpWidget(
      const MaterialApp(debugShowCheckedModeBanner: false, home: SetupScreen()),
    );
    await t.pumpAndSettle();
    addTearDown(t.view.reset);
  }

  Future<void> shot(WidgetTester t, String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  Future<void> answer(WidgetTester t, int times) async {
    for (var i = 0; i < times; i++) {
      await t.tap(find.text(i.isOdd ? 'Lights are on' : 'Lights are off'));
      await t.pump();
      expect(find.text('Checking…'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
    }
  }

  testWidgets('finds the signal and follows the car', (t) async {
    await open(t, follows: true);
    expect(find.text('Switch your headlights OFF'), findsOneWidget);
    await answer(t, 1);
    expect(find.text('Switch your headlights ON'), findsOneWidget);
    await shot(t, 'setup_headlights_on');
    await t.tap(find.text('Lights are on'));
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await answer(t, 2);
    final s = AppSettings.instance;
    expect(s.lightSignal, (key: 'night:mode', on: '1', off: '0'));
    expect(s.theme, ThemeChoice.followCar);
    expect(find.text('Start driving'), findsOneWidget);
    await shot(t, 'setup_headlights_found');
    expect(t.takeException(), isNull);
  });

  testWidgets('keeps a theme picked on purpose', (t) async {
    await open(
      t,
      follows: true,
      prefs: {'setupCarDone': true, 'theme': ThemeChoice.day.index},
    );
    await answer(t, 4);
    expect(AppSettings.instance.theme, ThemeChoice.day);
    expect(AppSettings.instance.lightSignal, isNotNull);
  });

  testWidgets('no signal: try again, or go on without', (t) async {
    await open(t, follows: false);
    await answer(t, 4);
    expect(find.text('No signal found'), findsOneWidget);
    await shot(t, 'setup_headlights_none');
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    await answer(t, 4);
    await t.tap(find.text('Continue without it'));
    await t.pumpAndSettle();
    expect(AppSettings.instance.lightSignal, isNull);
    expect(AppSettings.instance.theme, ThemeChoice.auto);
    expect(SetupStatus.instance.allDone, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('leaving the step drops the reading', (t) async {
    await open(t, follows: true);
    await t.tap(find.text('Lights are off'));
    await t.pump();
    await t.tap(find.text('Add your car'));
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await t.tap(find.text('Set up headlights'));
    await t.pumpAndSettle();
    expect(find.text('Check 1 of 4'), findsOneWidget);
  });

  testWidgets('skipped steps are marked and stay open', (t) async {
    await open(
      t,
      follows: true,
      prefs: {
        'setupSkipped': ['headlights'],
      },
    );
    expect(find.text('Not in the car'), findsOneWidget);
    await t.tap(find.text('Add your car'));
    await t.pumpAndSettle();
    expect(find.text('Skipped'), findsOneWidget);
    await shot(t, 'setup_skipped');
    expect(SetupStatus.instance.remaining, 1);
  });

  testWidgets('setup is finished without a car', (t) async {
    await open(t, follows: true, prefs: {});
    expect(find.text('Step 4 of 4'), findsOneWidget);
    await answer(t, 4);
    expect(SetupStatus.instance.allDone, isTrue);
    expect(SetupStatus.instance.isDone(SetupStep.car), isFalse);
    expect(find.text('4 of 4 done'), findsOneWidget);
    expect(find.text('Start driving'), findsOneWidget);
    expect(AppSettings.instance.hasCarPicture, isFalse);
    expect(find.byType(CarView), findsNothing); // no Aqua nobody chose
  });

  testWidgets('the headlight step shows the chosen car', (t) async {
    await open(t, follows: true, prefs: {'carPhoto': 'red'});
    expect(t.widget<CarView>(find.byType(CarView)).example?.name, 'red');
  });

  // Common head unit shapes: nothing may overflow.
  for (final size in const [Size(1024, 600), Size(800, 480), Size(1280, 480)]) {
    testWidgets('fits ${size.width}x${size.height}', (t) async {
      await open(t, follows: true);
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await shot(t, 'setup_${size.width.toInt()}x${size.height.toInt()}');
    });
  }
}
