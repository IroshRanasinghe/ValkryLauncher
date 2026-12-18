// Setup wizard: the driver's own car photo on the car step.
import 'dart:io';

import 'package:car_launcher/services/car_list.dart';
import 'package:car_launcher/screens/set_wheels_page.dart';
import 'package:car_launcher/screens/setup_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  final photo = File('assets/cars/aqua_photo/grey_front.webp').absolute.path;
  late List<String> deleted;

  Future<void> open(
    WidgetTester t, {
    Map<String, Object> prefs = const {},
    String? picks,
    Size? size,
  }) async {
    deleted = [];
    // A picture still loading when the last test ended would never finish.
    imageCache
      ..clear()
      ..clearLiveImages();
    await shoot(t, 'setup', prefs: prefs, screen: const SetupScreen());
    // After shoot, which sets its own platform mocks.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/extra'),
      (c) async {
        if (c.method == 'pickCarImage') return picks;
        if (c.method == 'deleteFile') {
          deleted.add((c.arguments as Map)['path'] as String);
          return true;
        }
        return null;
      },
    );
    addTearDown(t.view.reset);
    if (size != null) {
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
    }
    await t.pumpWidget(
      const MaterialApp(debugShowCheckedModeBanner: false, home: SetupScreen()),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Add your car').first);
    await t.pump();
    await t.tap(find.text('Add your car').first);
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.pump();
    await t.tap(find.text(label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('a picked photo is used and its wheels can be set', (t) async {
    await open(t, picks: photo);
    await press(t, 'Use my own photo');
    expect(AppSettings.instance.carImagePath, photo);
    expect(find.byType(SetWheelsPage), findsOneWidget);
    Navigator.of(t.element(find.byType(SetWheelsPage))).pop();
    await t.pumpAndSettle();
    expect(find.text('Change photo'), findsOneWidget);
    expect(find.text('Use my own photo'), findsNothing);
    expect(find.text('Remove car'), findsNothing);
  });

  testWidgets('cancelling the photo picker changes nothing', (t) async {
    await open(t);
    await press(t, 'Use my own photo');
    expect(AppSettings.instance.carImagePath, isNull);
    expect(find.byType(SetWheelsPage), findsNothing);
    // Built-in cars aren't offered: buyers add their own.
    expect(find.text(toyotaAqua.name), findsNothing);
    expect(find.text('No picture'), findsNothing);
  });

  testWidgets('removing asks first, then the Aqua is back', (t) async {
    await open(t, prefs: {'carImagePath': photo, 'carPhoto': 'blue'});
    await press(t, 'Remove photo');
    await press(t, 'Cancel');
    await t.pumpAndSettle();
    expect(AppSettings.instance.carImagePath, photo);
    await press(t, 'Remove photo');
    await press(t, 'Remove');
    await t.pumpAndSettle();
    expect(AppSettings.instance.carImagePath, isNull);
    expect(AppSettings.instance.carPhoto, 'blue');
    expect(deleted, [photo]);
    expect(find.text('Use my own photo'), findsOneWidget);
  });

  testWidgets('no car yet: brand, model and name are not asked', (t) async {
    await open(t);
    expect(find.text('About you and your car'), findsNothing);
  });

  testWidgets('with their own photo: brand, model and name can be added', (
    t,
  ) async {
    await open(t, prefs: {'carImagePath': photo});
    expect(find.text('About you and your car'), findsOneWidget);
    expect(find.text('Add brand'), findsOneWidget);
    for (final (button, typed) in const [
      ('Add model', 'Vitz'),
      ('Add your name', 'Kasun'),
    ]) {
      await t.ensureVisible(find.text(button));
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), typed);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text(typed), findsOneWidget, reason: 'shown on its button');
    }
    final s = AppSettings.instance;
    expect(s.carModelName, 'Vitz');
    expect(s.userName, 'Kasun');
  });

  // Common head unit shapes: an overflow fails the test by itself.
  for (final size in const [Size(1024, 600), Size(800, 480), Size(1280, 480)]) {
    for (final own in [false, true]) {
      testWidgets('fits $size, own photo: $own', (t) async {
        await open(
          t,
          prefs: {'carPhoto': 'blue', if (own) 'carImagePath': photo},
          size: size,
        );
        // Wait for the car's picture to load.
        bool loaded() => t
            .widgetList<RawImage>(find.byType(RawImage))
            .any((w) => w.image != null);
        for (var i = 0; i < 10 && !loaded(); i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await t.pump(const Duration(seconds: 1));
        }
        expect(loaded(), isTrue);
        expect(t.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'goldens/setup_car_${own ? 'own' : 'aqua'}_${size.width.toInt()}.png',
          ),
        );
      });
    }
  }
}
