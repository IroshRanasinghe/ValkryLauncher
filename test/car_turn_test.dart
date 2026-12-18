// Turning the car and keeping a side.
import 'dart:io';

import 'package:car_launcher/screens/home_car.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/start_splash.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_lamps.dart';
import 'package:car_launcher/widgets/car_turner.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:car_launcher/widgets/painted_car.dart';
import 'package:car_launcher/widgets/turn_pictures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

Future<AppSettings> load(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(
    prefs.map((k, v) => MapEntry('flutter.$k', v)),
  );
  await AppSettings.load();
  return AppSettings.instance;
}

/// The car pictures on screen that come from the built-in [file].
Finder aqua(String file) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName == 'assets/cars/aqua_photo/$file',
);

final anyAqua = find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName.startsWith('assets/cars/aqua_photo/'),
);

Finder mirrored(Finder of) => find.ancestor(
  of: of,
  matching: find.byWidgetPredicate(
    (w) => w is Transform && w.transform.storage[0] == -1,
  ),
);

final nightRoad = find.byWidgetPredicate(
  (w) =>
      w is CustomPaint &&
      w.painter.runtimeType.toString() == '_NightRoadPainter',
);

void main() {
  setUpAll(loadFonts);
  setUp(() => CarStage.animate = false);

  group('sides', () {
    test('black and grey have four sides, other paints two', () {
      for (final p in aquaPaints) {
        expect(
          p.sides,
          p.name == 'black' || p.name == 'grey'
              ? [CarSide.right, CarSide.front, CarSide.left, CarSide.rear]
              : [CarSide.right, CarSide.left],
          reason: p.name,
        );
      }
    });

    test('every side of every paint has a picture', () {
      for (final p in aquaPaints) {
        for (final side in p.sides) {
          final files = switch (p.imageFor(side)) {
            AssetImage(:final assetName) => [assetName],
            PaintedCarImage(:final photo, :final mask) => [photo, mask],
            _ => fail('${p.name} $side'),
          };
          for (final file in files) {
            expect(File(file).existsSync(), isTrue, reason: file);
          }
        }
      }
      expect(
        aquaPaint('grey')!.imageFor(CarSide.front),
        const AssetImage('assets/cars/aqua_photo/grey_front.webp'),
      );
    });

    test('the right side shows until the driver turns the car', () async {
      final s = await load({'carPhoto': 'grey'});
      expect(s.carSide, CarSide.right);
    });

    test('the chosen side survives a restart', () async {
      final s = await load({'carPhoto': 'grey'});
      var told = 0;
      void listen() => told++;
      s.addListener(listen);
      s.carAngle = CarSide.front.angle;
      s.removeListener(listen);
      expect(told, 1);
      await AppSettings.load();
      expect(AppSettings.instance.carAngle, 90);
      expect(AppSettings.instance.carSide, CarSide.front);
    });

    test('a paint without that side shows the right side meanwhile', () async {
      final s = await load({'carPhoto': 'grey', 'carAngle': 90});
      s.carPhoto = 'blue';
      expect(s.carSide, CarSide.right);
      s.carPhoto = 'grey';
      expect(s.carSide, CarSide.front);
    });

    test('an angle with no picture shows the right side', () async {
      final s = await load({'carPhoto': 'black', 'carAngle': 45});
      expect(s.carSide, CarSide.right);
      expect(s.carTurn, isNull);
    });

    test('grey has a picture every 5 degrees between its sides', () {
      final grey = aquaPaint('grey')!;
      for (var a = 0; a < 360; a += CarPaint.turnStep) {
        final image = grey.turnImage(a);
        if (a % 90 == 0) {
          expect(image, isNull, reason: 'the side has its own photo');
        } else {
          expect(File((image! as AssetImage).assetName).existsSync(), isTrue, reason: '$a');
        }
      }
      expect(aquaPaint('black')!.turnImage(45), isNull);
    });

    test('grey has a small picture for every degree', () {
      for (var a = 0; a < 360; a++) {
        final file = aquaPaint('grey')!.moveAsset(a);
        expect(File(file).existsSync(), isTrue, reason: file);
      }
    });

    testWidgets('small pictures load all round, then each degree nearby', (
      t,
    ) async {
      await t.runAsync(() async {
        final p = TurnPictures(aquaPaint('grey')!, 350);
        expect(p.nearest, isNull);
        Future<void> loaded(bool Function() done) async {
          for (var i = 0; i < 200 && !done(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(done(), isTrue, reason: '${p.loaded.toList()}');
        }

        // Every fourth, and each degree from 326 round to 14.
        bool near(int from, int to) =>
            [for (var a = from; a <= to; a++) a % 360].every(p.loaded.contains);
        await loaded(() => near(326, 374));
        expect(
          [for (var a = 0; a < 360; a += 4) a].every(p.loaded.contains),
          isTrue,
        );
        expect(p.nearest!.width, 560);

        p.angle = 180;
        await loaded(() => near(156, 204));
        expect(p.loaded, isNot(contains(351)), reason: 'given back');
        expect(p.loaded.length, lessThan(150));
        p.dispose();
      });
    });

    test('the saved angle picks the nearest picture', () async {
      for (final (saved, turn, side) in [
        (45, 45, CarSide.right),
        (47, 45, CarSide.right),
        (88, null, CarSide.front),
        (359, null, CarSide.right),
        (-45, 315, CarSide.right),
        (400, 40, CarSide.right),
      ]) {
        final s = await load({'carPhoto': 'grey', 'carAngle': saved});
        expect(s.carTurn, turn, reason: '$saved');
        expect(s.carSide, side, reason: '$saved');
      }
    });

    test('every view has a name', () {
      expect(viewLabel(0), 'Right side');
      expect(viewLabel(45), 'Front right');
      expect(viewLabel(90), 'Front');
      expect(viewLabel(135), 'Front left');
      expect(viewLabel(225), 'Rear left');
      expect(viewLabel(315), 'Rear right');
    });
  });

  group('home screen car', () {
    Future<void> home(WidgetTester t, Map<String, Object> prefs) async {
      await load(prefs);
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: HomeCar(night: true))),
      );
    }

    testWidgets('shows the chosen front', (t) async {
      await home(t, {'carPhoto': 'grey', 'carAngle': 90});
      expect(aqua('grey_front.webp'), findsWidgets);
      expect(aqua('grey.webp'), findsNothing);
    });

    testWidgets('shows the angle between two sides', (t) async {
      await home(t, {'carPhoto': 'grey', 'carAngle': 45});
      expect(aqua('grey_turn/045.webp'), findsWidgets);
      expect(aqua('grey.webp'), findsNothing);
      expect(mirrored(aqua('grey_turn/045.webp').first), findsNothing);
      // No lamps: they are only measured for the four sides.
      expect(find.byType(CarLamps), findsNothing);
    });

    testWidgets('between sides the car rides the bumps', (t) async {
      CarStage.animate = true;
      DriveTracker.instance.speedKmh = 50;
      addTearDown(() => DriveTracker.instance.speedKmh = 0);
      await home(t, {'carPhoto': 'grey', 'carAngle': 45, 'nightRoad': true});
      await t.pump(const Duration(milliseconds: 100));
      expect(aqua('grey_turn/045.webp'), findsWidgets);
      expect(nightRoad, findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('shows the left side as a mirrored right side', (t) async {
      await home(t, {'carPhoto': 'grey', 'carAngle': 180});
      expect(aqua('grey.webp'), findsWidgets);
      expect(mirrored(aqua('grey.webp').first), findsOneWidget);
    });

    testWidgets('does not mirror the right side', (t) async {
      await home(t, {'carPhoto': 'grey'});
      expect(mirrored(aqua('grey.webp').first), findsNothing);
    });

    testWidgets('an own photo is never turned', (t) async {
      await home(t, {
        'carPhoto': 'grey',
        'carAngle': 45,
        'carImagePath': File('assets/icons/radio.png').absolute.path,
      });
      expect(anyAqua, findsNothing);
      expect(find.byType(Image), findsWidgets);
      expect(mirrored(find.byType(Image).first), findsNothing);
    });

    testWidgets('the night road runs the way the car faces', (t) async {
      CarStage.animate = true;
      DriveTracker.instance.speedKmh = 50;
      addTearDown(() => DriveTracker.instance.speedKmh = 0);
      for (final (angle, roads, flips) in [
        (0, 1, 0),
        (180, 1, 1),
        (90, 0, 0),
      ]) {
        await home(t, {
          'carPhoto': 'grey',
          'carAngle': angle,
          'nightRoad': true,
        });
        await t.pump(const Duration(milliseconds: 100));
        expect(nightRoad, findsNWidgets(roads), reason: '$angle');
        if (roads == 1) expect(mirrored(nightRoad), findsNWidgets(flips));
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('the headlights welcome screen shows the front if it can', (
    t,
  ) async {
    for (final (paint, picture) in [
      ('grey', aqua('grey_front.webp')),
      (
        'red',
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image == aquaPaint('red')!.imageFor(CarSide.right),
        ),
      ),
    ]) {
      await load({'carPhoto': paint, 'splashStyle': 'headlights'});
      await t.pumpWidget(const MaterialApp(home: StartSplash(seconds: 3)));
      await t.pump(const Duration(milliseconds: 1500));
      expect(picture, findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the welcome screen keeps the right side', (t) async {
    await load({'carPhoto': 'grey', 'carAngle': 90, 'splashStyle': 'showroom'});
    await t.pumpWidget(const MaterialApp(home: StartSplash(seconds: 3)));
    await t.pump(const Duration(milliseconds: 500));
    // More than one: the car is drawn in layers, with a reflection.
    expect(aqua('grey.webp'), findsWidgets);
    expect(aqua('grey_front.webp'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('front and rear ride the bumps but do not tilt', (t) async {
    await load({'carPhoto': 'grey'});
    Future<Rect> at(CarMotion motion) async {
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 600,
              height: 237,
              child: CarView(
                color: Colors.grey,
                night: true,
                side: CarSide.front,
                motion: motion,
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(aqua('grey_front.webp'), findsOneWidget);
      return t.getRect(aqua('grey_front.webp'));
    }

    await t.runAsync(() async {
      await at(CarMotion.still);
      await precacheImage(
        const AssetImage('assets/cars/aqua_photo/grey_front.webp'),
        t.element(find.byType(CarView)),
      );
    });
    final still = await at(CarMotion.still);
    final moved = await at(
      const CarMotion(wheelAngle: 1, pitch: 0.03, lift: 3),
    );
    expect(still.size, const Size(600, 237));
    expect(moved.size, still.size);
    // 3 photo pixels at half size.
    expect(moved.top - still.top, moreOrLessEquals(1.5, epsilon: 0.01));
    expect(moved.left, still.left);
  });

  group('turning the car', () {
    Future<AppSettings> turner(
      WidgetTester t,
      Map<String, Object> prefs, {
      bool noAnimations = false,
    }) async {
      final s = await load(prefs);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: noAnimations),
              child: const Scaffold(
                body: Center(
                  child: SizedBox(width: 520, child: CarTurner(night: true)),
                ),
              ),
            ),
          ),
        ),
      );
      return s;
    }

    Future<void> tap(WidgetTester t, String tooltip) async {
      await t.tap(find.byTooltip(tooltip));
      await t.pumpAndSettle();
    }

    testWidgets('forward goes full circle', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      expect(find.text('Right side'), findsOneWidget);
      for (final side in [
        CarSide.front,
        CarSide.left,
        CarSide.rear,
        CarSide.right,
      ]) {
        await tap(t, 'Turn forward');
        expect(s.carAngle, side.angle);
        expect(find.text(side.label), findsOneWidget);
        expect(t.widget<CarView>(find.byType(CarView)).side, side);
      }
    });

    testWidgets('back goes the other way', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      await tap(t, 'Turn back');
      expect(s.carAngle, 270);
    });

    testWidgets('a paint with two sides goes between them', (t) async {
      final s = await turner(t, {'carPhoto': 'blue'});
      await tap(t, 'Turn forward');
      expect(s.carAngle, 180);
      await tap(t, 'Turn forward');
      expect(s.carAngle, 0);
    });

    testWidgets('one swipe turns one side, however long', (t) async {
      final s = await turner(t, {'carPhoto': 'black'});
      await t.drag(find.byType(CarView), const Offset(-100, 0));
      await t.pumpAndSettle();
      expect(s.carAngle, 90);
      await t.drag(find.byType(CarView), const Offset(300, 0));
      await t.pumpAndSettle();
      expect(s.carAngle, 0);
    });

    testWidgets('a tiny drag does not turn the car', (t) async {
      final s = await turner(t, {'carPhoto': 'black'});
      await t.drag(find.byType(CarView), const Offset(-40, 0));
      await t.pumpAndSettle();
      expect(s.carAngle, 0);
    });

    testWidgets('quick turns all count and the last side stays', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byTooltip('Turn forward'));
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(s.carAngle, 270);
      await t.pumpAndSettle();
      expect(find.text('Rear'), findsOneWidget);
      expect(find.byType(CarView), findsOneWidget);
    });

    testWidgets('both sides show during a turn', (t) async {
      await turner(t, {'carPhoto': 'black'});
      await t.tap(find.byTooltip('Turn forward'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(CarView), findsNWidgets(2));
      // A new paint without a front must not ask for a picture it lacks.
      AppSettings.instance.carPhoto = 'blue';
      await t.pump();
      for (final v in t.widgetList<CarView>(find.byType(CarView))) {
        expect(aquaPaint('blue')!.sides, contains(v.side));
      }
      await t.pumpAndSettle();
    });

    testWidgets('changes at once when animations are off', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'}, noAnimations: true);
      await t.tap(find.byTooltip('Turn forward'));
      await t.pump();
      expect(s.carAngle, 90);
      expect(find.byType(CarView), findsOneWidget);
    });

    testWidgets('grey follows the finger and stays where it stops', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      final car = find.byType(CarView);
      final g = await t.startGesture(t.getCenter(car));
      await g.moveBy(const Offset(-30, 0)); // past the touch slop
      await t.pump();
      final seen = <int?>{};
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(-6.5, 0));
        await t.pump(const Duration(milliseconds: 50));
        seen.add(t.widget<CarView>(car).turn);
      }
      expect(seen.length, greaterThan(6), reason: 'turns step by step');
      expect(s.carAngle, 0, reason: 'not saved while the finger is down');
      // Held still, so it does not run on.
      await t.pump(const Duration(milliseconds: 300));
      await g.moveBy(Offset.zero, timeStamp: const Duration(seconds: 2));
      await g.up(timeStamp: const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(s.carAngle, inInclusiveRange(30, 70));
      expect(s.carAngle % CarPaint.turnStep, 0);
      expect(t.widget<CarView>(car).turn, s.carAngle);
      expect(find.text('Front right'), findsOneWidget);
    });

    testWidgets('the last picture stays until the next one is loaded', (
      t,
    ) async {
      await turner(t, {'carPhoto': 'grey'});
      // Flutter keeps the old picture only while it is the same image widget.
      final picture = t.state(find.byType(Image));
      for (final angle in [0, 5, 90, 95, 180, 185, 270, 355]) {
        AppSettings.instance.carAngle = angle;
        await t.pump();
        expect(t.state(find.byType(Image)), same(picture), reason: '$angle');
      }
    });

    testWidgets('while it turns, every degree has its own picture', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      // Each picture needs real time to decode, then a pump to arrive.
      Future<void> load() async {
        for (var i = 0; i < 250; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 6)),
          );
          await t.pump();
        }
      }

      await load();
      await t.pump();
      final car = find.byType(CarView);
      expect(t.widget<CarView>(car).moving, isNull, reason: 'sharp at rest');
      final g = await t.startGesture(t.getCenter(car));
      await g.moveBy(const Offset(-30, 0));
      await t.pump();
      // A jump this big needs the pictures further on; a finger takes time.
      await load();
      final seen = <Object>[];
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-1.8, 0)); // about one degree
        await t.pump();
        // The picture itself: each rebuild gets the same one for an angle.
        seen.add(t.widget<CarView>(car).moving!.$1);
      }
      expect(seen.toSet().length, greaterThanOrEqualTo(9));
      await g.up();
      await t.pump(const Duration(seconds: 1));
      await load();
      await t.pumpAndSettle();
      expect(t.widget<CarView>(car).moving, isNull, reason: 'sharp again');
      expect(s.carAngle % CarPaint.turnStep, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('a flick keeps turning a little', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      await t.fling(find.byType(CarView), const Offset(-80, 0), 800);
      final saved = s.carAngle;
      expect(saved, greaterThan(60), reason: 'saved as soon as it is let go');
      await t.pumpAndSettle();
      expect(s.carAngle, saved);
      expect(
        t.widget<CarView>(find.byType(CarView)).turn ?? s.carSide.angle,
        saved,
      );
    });

    testWidgets('swiping right turns grey the other way', (t) async {
      final s = await turner(t, {'carPhoto': 'grey'});
      await t.drag(find.byType(CarView), const Offset(60, 0));
      await t.pumpAndSettle();
      expect(s.carAngle, inInclusiveRange(270, 355));
    });

    testWidgets('arrows go from between sides to the next side', (t) async {
      final s = await turner(t, {'carPhoto': 'grey', 'carAngle': 45});
      await tap(t, 'Turn forward');
      expect(s.carAngle, 90);
      s.carAngle = 45;
      await t.pumpAndSettle();
      await tap(t, 'Turn back');
      expect(s.carAngle, 0);
      await tap(t, 'Turn back');
      expect(s.carAngle, 270);
    });

    testWidgets('an arrow turns grey through the angles between', (t) async {
      await turner(t, {'carPhoto': 'grey'});
      await t.tap(find.byTooltip('Turn forward'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(find.byType(CarView), findsOneWidget);
      expect(
        t.widget<CarView>(find.byType(CarView)).turn,
        inExclusiveRange(0, 90),
      );
      // A paint without those pictures is picked halfway.
      AppSettings.instance.carPhoto = 'blue';
      await t.pump();
      expect(t.widget<CarView>(find.byType(CarView)).turn, isNull);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    Future<void> carPage(WidgetTester t, Map<String, Object> prefs) async {
      await load(prefs);
      t.view.physicalSize = const Size(3088, 1440);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(home: SettingsScreen(section: SettingsSection.car)),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.byType(CarView));
      await t.pumpAndSettle();
    }

    testWidgets('the page still scrolls with a finger on the car', (t) async {
      await carPage(t, {'carPhoto': 'grey'});
      final before = t.getTopLeft(find.byType(CarTurner)).dy;
      await t.drag(
        find.byType(CarView),
        const Offset(0, 120),
        warnIfMissed: false,
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byType(CarTurner)).dy, greaterThan(before));
      expect(AppSettings.instance.carAngle, 0);
    });

    testWidgets('screenshots of the car page', (t) async {
      await carPage(t, {'carPhoto': 'grey'});
      Future<void> picture(String name) => expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
      // Let the pictures decode.
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await t.ensureVisible(find.byTooltip('Turn forward'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Turn forward'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      await picture('settings_car_turning');
      await t.pumpAndSettle();
      expect(AppSettings.instance.carSide, CarSide.front);
      await picture('settings_car_front');
      await t.drag(find.byType(CarView), const Offset(-70, 0));
      await t.pumpAndSettle();
      expect(AppSettings.instance.carTurn, isNotNull);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await t.pumpAndSettle();
      await picture('settings_car_between');
    });

    testWidgets('an own photo cannot be turned', (t) async {
      await carPage(t, {
        'carPhoto': 'grey',
        'carAngle': 90,
        'carImagePath': File('assets/icons/radio.png').absolute.path,
      });
      expect(find.byType(CarTurner), findsNothing);
      expect(anyAqua, findsNothing);
    });
  });
}
