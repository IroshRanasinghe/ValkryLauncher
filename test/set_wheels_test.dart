// Marking the wheels on the driver's own photo, and the photo turning them.
import 'dart:io';

import 'package:car_launcher/screens/set_wheels_page.dart';
import 'package:car_launcher/services/car_wheels.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:car_launcher/widgets/photo_wheels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

final photo = File('assets/cars/aqua_photo/grey.webp').absolute.path;

Future<AppSettings> load([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues({
    'flutter.carImagePath': photo,
    for (final e in prefs.entries) 'flutter.${e.key}': e.value,
  });
  await AppSettings.load();
  return AppSettings.instance;
}

/// Pictures only load outside the test's fake time.
Future<void> settle(WidgetTester t) => t.runAsync(() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await t.pump();
  }
});

Future<void> openPage(WidgetTester t) async {
  t.view.physicalSize = const Size(1024, 600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.runAsync(
    () => t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => SetWheelsPage.open(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await t.runAsync(() async {
    await t.tap(find.text('open'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  });
  await settle(t);
}

/// Where a point of the photo (as shares of it) is on screen.
Offset onScreen(WidgetTester t, double x, double y) {
  final box = t.renderObject<RenderBox>(find.byKey(const ValueKey('wheels')));
  return box.localToGlobal(Offset(x * box.size.width, y * box.size.height));
}

void main() {
  setUpAll(loadFonts);

  const exact = CarWheels(
    PhotoWheel(189.75 / 1200, 380.5 / 474, 68 / 1200),
    PhotoWheel(968.45 / 1200, 380.2 / 474, 68 / 1200),
  );

  test('wheels are kept, and forgotten with the photo', () async {
    final s = await load();
    expect(s.carWheels, isNull);
    s.carWheels = exact;
    expect(s.carWheels, exact);
    s.carImagePath = photo; // same photo
    expect(s.carWheels, exact);
    s.carImagePath = '/another.png';
    expect(s.carWheels, isNull);
  });

  test('damaged wheels are ignored and wild ones kept in range', () {
    expect(CarWheels.fromList(null), isNull);
    expect(CarWheels.fromList(['1', '2']), isNull);
    expect(CarWheels.fromList(['a', '0', '0', '0', '0', '0']), isNull);
    expect(CarWheels.fromList(['NaN', '0', '0', '0', '0', '0']), isNull);
    final w = CarWheels.fromList(['-3', '9', '0', '1', '1', '5'])!;
    expect(w.left, const PhotoWheel(0, 1, PhotoWheel.minRadius));
    expect(w.right, const PhotoWheel(1, 1, PhotoWheel.maxRadius));
  });

  testWidgets('drag a circle, then save', (t) async {
    final s = await load();
    await openPage(t);
    const start = CarWheels.guess;
    final g = await t.startGesture(onScreen(t, start.left.x, start.left.y));
    await g.moveTo(onScreen(t, 0.25, 0.7));
    await g.up();
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pump();
    expect(s.carWheels!.left.x, closeTo(0.25, 0.001));
    expect(s.carWheels!.left.y, closeTo(0.7, 0.001));
    expect(s.carWheels!.left.radius, start.left.radius);
    expect(s.carWheels!.right, start.right);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('arrows follow the screen on a flipped photo', (t) async {
    final s = await load({'carImageFlip': true});
    await openPage(t);
    await t.tap(find.byTooltip('Right'));
    await t.tap(find.byTooltip('Bigger'));
    await t.pump();
    await t.tap(find.text('Save'));
    expect(s.carWheels!.left.radius, greaterThan(CarWheels.guess.left.radius));
    // Mirrored: to the right on screen is to the left on the photo.
    expect(s.carWheels!.left.x, lessThan(CarWheels.guess.left.x));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('leaving without saving changes nothing', (t) async {
    final s = await load();
    await openPage(t);
    await t.tap(find.byTooltip('Up'));
    await t.tap(find.text('Flip'));
    await t.pump();
    await t.tap(find.byType(BackButton));
    await t.pump();
    expect(s.carWheels, isNull);
    expect(s.carImageFlip, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('leaving before the photo has loaded', (t) async {
    await load();
    await t.pumpWidget(
      MaterialApp(
        home: SetWheelsPage(image: FileImage(File('/not/there.png'))),
      ),
    );
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });

  testWidgets('the photo turns its wheels only once they are set', (t) async {
    final s = await load();
    Future<void> show(CarMotion motion) async {
      await t.runAsync(
        () => t.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 600,
                child: CarView(
                  key: UniqueKey(),
                  color: Colors.grey,
                  night: true,
                  motion: motion,
                ),
              ),
            ),
          ),
        ),
      );
      await settle(t);
    }

    const moving = CarMotion(wheelAngle: 1, pitch: 0.02, lift: 3);
    await show(moving);
    expect(find.byType(MovingPhoto), findsNothing);
    s.carWheels = exact;
    await show(CarMotion.still);
    expect(find.byType(MovingPhoto), findsNothing);
    final still = t.getSize(find.byType(CarView));
    await show(moving);
    expect(find.byType(MovingPhoto), findsOneWidget);
    // The car keeps its size when it starts to move.
    expect(t.getSize(find.byType(CarView)), still);
    expect(t.takeException(), isNull);
  });
}
