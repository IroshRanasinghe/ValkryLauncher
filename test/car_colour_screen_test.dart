// Choosing the built-in car's paint.
import 'dart:async';
import 'dart:io';

import 'package:car_launcher/screens/car_colour_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/settings_sheet.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

Future<AppSettings> show(
  WidgetTester t,
  Map<String, Object> prefs, {
  Widget screen = const SettingsScreen(section: SettingsSection.car),
  Size size = const Size(1235, 576),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(
    prefs.map((k, v) => MapEntry('flutter.$k', v)),
  );
  await AppSettings.load();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(MaterialApp(home: screen));
  await t.pumpAndSettle();
  return AppSettings.instance;
}

/// Paints the car before the page opens, as the home screen does.
Future<void> loadPaint(String name) {
  // An earlier test may have left this paint half loaded.
  imageCache
    ..clear()
    ..clearLiveImages();
  final done = Completer<void>();
  aquaPaint(name)!
      .imageFor(CarSide.right)
      .resolve(ImageConfiguration.empty)
      .addListener(
        ImageStreamListener((_, _) {
          if (!done.isCompleted) done.complete();
        }),
      );
  return done.future;
}

void main() {
  setUpAll(loadFonts);

  testWidgets('one tap changes and saves the colour', (t) async {
    final s = await show(t, {
      'carPhoto': 'grey',
      'carBrand': 'Toyota',
      'carModelName': 'Aqua',
    });
    await t.tap(find.text('Colour'));
    await t.pumpAndSettle();
    expect(find.byType(CarColourScreen), findsOneWidget);
    for (final p in aquaPaints) {
      expect(
        find.descendant(
          of: find.byType(AquaPaintPicker),
          matching: find.text(p.label),
        ),
        findsOneWidget,
        reason: p.label,
      );
    }
    await t.tap(find.text('Super red V'));
    await t.pumpAndSettle();
    expect(s.carPhoto, 'red');
    expect(s.carColor, aquaPaint('red')!.color);
    // In the list and above the car; the screen stays open to try more.
    expect(find.text('Super red V'), findsNWidgets(2));
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.byType(CarColourScreen), findsNothing);
    expect(find.text('Toyota Aqua'), findsOneWidget);
  });

  testWidgets('shows the side of the car, and keeps the chosen side', (
    t,
  ) async {
    final s = await show(t, {
      'carPhoto': 'grey',
      'carAngle': CarSide.front.angle,
    }, screen: const CarColourScreen());
    expect(t.widget<CarView>(find.byType(CarView)).side, CarSide.right);
    await t.tap(find.text('Black mica'));
    await t.pumpAndSettle();
    expect(s.carSide, CarSide.front);
  });

  testWidgets('the old colour stays until the new one is painted', (t) async {
    await show(t, {'carPhoto': 'grey'}, screen: const CarColourScreen());
    String shown() => t.widget<CarView>(find.byType(CarView)).example!.name;
    await t.tap(find.text('Orange metallic'));
    await t.pump();
    expect(AppSettings.instance.carPhoto, 'orange');
    expect(shown(), 'grey');
    for (var i = 0; i < 50 && shown() == 'grey'; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    expect(shown(), 'orange');
  });

  testWidgets('no Colour button when the app has nothing to paint', (t) async {
    await show(t, {});
    expect(find.text('Colour'), findsNothing);
    await show(t, {
      'carPhoto': 'grey',
      'carImagePath': File('assets/icons/radio.png').absolute.path,
    });
    expect(find.text('Colour'), findsNothing);
  });

  testWidgets('the page has no second colour picker', (t) async {
    await show(t, {'carPhoto': 'grey'});
    expect(find.byType(AquaPaintPicker), findsNothing);
  });

  // An overflow fails the test by itself.
  for (final (size, scale) in const [
    (Size(1235, 576), 1.0),
    (Size(1029, 480), 1.0),
    (Size(1029, 480), 1.6),
    (Size(800, 480), 1.6),
    (Size(400, 800), 1.6),
  ]) {
    testWidgets('every colour can be reached at $size x$scale', (t) async {
      final s = await show(
        t,
        {'carPhoto': 'grey'},
        screen: const CarColourScreen(),
        size: size,
        textScale: scale,
      );
      for (final p in aquaPaints) {
        final tile = find.descendant(
          of: find.byType(AquaPaintPicker),
          matching: find.widgetWithText(InkWell, p.label),
        );
        await t.ensureVisible(tile);
        await t.pumpAndSettle();
        expect(t.getSize(tile).height, greaterThanOrEqualTo(48));
        await t.tap(tile);
        await t.pumpAndSettle();
        expect(s.carPhoto, p.name);
      }
    });
  }

  for (final (name, size, night) in const [
    ('wide', Size(1235, 576), true),
    ('wide_light', Size(1235, 576), false),
    ('narrow', Size(600, 1000), true),
  ]) {
    testWidgets('screenshot $name', (t) async {
      await shoot(
        t,
        'car_colour_$name',
        prefs: {
          'carPhoto': 'blue',
          'carBrand': 'Toyota',
          'carModelName': 'Aqua',
        },
        night: night,
        size: size,
        before: () => t.runAsync(() => loadPaint('blue')),
        screen: const CarColourScreen(),
      );
    });
  }
}
