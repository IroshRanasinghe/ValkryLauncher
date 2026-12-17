// The car profile card at the top of Settings > Car.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:car_launcher/screens/car_profile_card.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_turner.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

const aqua = {
  'carPhoto': 'grey',
  'carBrand': 'Toyota',
  'carModelName': 'Aqua',
  'carYear': '2012',
  'engineSize': '1500CC',
  'carPlate': 'CAB-1234',
};

Future<AppSettings> page(
  WidgetTester t,
  Map<String, Object> prefs, {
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
  await t.pumpWidget(
    const MaterialApp(home: SettingsScreen(section: SettingsSection.car)),
  );
  await t.pumpAndSettle();
  return AppSettings.instance;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder inDialog(String text) =>
    find.descendant(of: find.byType(Dialog), matching: find.text(text));

Future<void> type(WidgetTester t, String text) async {
  await t.enterText(find.byType(TextField), text);
  await tap(t, find.text('Save'));
}

void main() {
  setUpAll(loadFonts);

  testWidgets('shows the car and its details', (t) async {
    await page(t, aqua);
    for (final text in [
      'Toyota Aqua',
      'Toyota',
      'Aqua',
      '2012',
      '1500CC',
      'CAB-1234',
      'Change picture',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.byType(CarView), findsOneWidget);
  });

  testWidgets('an empty car invites the driver to fill it in', (t) async {
    await page(t, {});
    expect(find.text('Your car'), findsOneWidget);
    expect(find.text('+ Not set'), findsNWidgets(4));
    expect(find.text('Add number plate'), findsOneWidget);
    expect(find.text('Add picture'), findsOneWidget);
    expect(find.byType(CarTurner), findsNothing);
  });

  testWidgets('brand comes from the list or is typed', (t) async {
    final s = await page(t, aqua);
    await tap(t, find.text('Brand'));
    await tap(t, inDialog('Honda'));
    expect(s.carBrand, 'Honda');
    expect(find.text('Honda'), findsOneWidget);
    await tap(t, find.text('Brand'));
    await t.scrollUntilVisible(
      inDialog('Other…'),
      100,
      scrollable: find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Scrollable),
      ),
    );
    await tap(t, inDialog('Other…'));
    await type(t, 'Proton');
    expect(s.carBrand, 'Proton');
  });

  testWidgets('model and number plate are typed, and can be cleared', (
    t,
  ) async {
    final s = await page(t, aqua);
    await tap(t, find.text('Model'));
    await type(t, 'Vitz');
    expect(s.carModelName, 'Vitz');
    expect(find.text('Vitz'), findsOneWidget);
    await tap(t, find.text('CAB-1234'));
    await type(t, 'cam-1');
    expect(s.carPlate, 'CAM-1');
    await tap(t, find.text('CAM-1'));
    await type(t, '');
    expect(s.carPlate, '');
    expect(find.text('Add number plate'), findsOneWidget);
  });

  testWidgets('one tap picks a year, starting at the saved one', (t) async {
    final s = await page(t, {...aqua, 'carYear': '1985'});
    await tap(t, find.text('Year'));
    // On screen without scrolling, though it is near the end.
    expect(inDialog('1985').hitTestable(), findsOneWidget);
    expect(inDialog('1980'), findsOneWidget);
    expect(inDialog('${DateTime.now().year}'), findsOneWidget);
    await tap(t, inDialog('1990'));
    expect(s.carYear, '1990');
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('a year that is not listed can be typed', (t) async {
    final s = await page(t, aqua);
    await tap(t, find.text('Year'));
    await tap(t, inDialog('Other…'));
    await type(t, '1972');
    expect(s.carYear, '1972');
    await tap(t, find.text('Year'));
    expect(inDialog('1972'), findsOneWidget);
  });

  testWidgets('cancelling Other keeps the old value', (t) async {
    final s = await page(t, aqua);
    await tap(t, find.text('Year'));
    await tap(t, inDialog('Other…'));
    await tap(t, find.text('Cancel'));
    expect(s.carYear, '2012');
  });

  testWidgets('an engine size typed earlier is kept as typed', (t) async {
    final s = await page(t, aqua);
    await tap(t, find.text('Engine size'));
    expect(inDialog('1500CC'), findsOneWidget);
    expect(inDialog('1500 cc'), findsNothing);
    await tap(t, inDialog('1500CC'));
    expect(s.engineSize, '1500CC');
    await tap(t, find.text('Engine size'));
    await tap(t, inDialog('660 cc'));
    expect(s.engineSize, '660 cc');
    expect(find.text('660 cc'), findsOneWidget);
  });

  testWidgets('the arrows beside the name turn the car', (t) async {
    final s = await page(t, aqua);
    expect(
      t.getCenter(find.byTooltip('Turn forward')).dy,
      lessThan(t.getRect(find.byType(CarView)).top),
    );
    await tap(t, find.byTooltip('Turn forward'));
    expect(s.carSide, CarSide.front);
    expect(find.text('Front'), findsOneWidget);
  });

  testWidgets('Change picture brings the picture options into view', (t) async {
    await page(t, aqua);
    expect(find.text('Choose a photo').hitTestable(), findsNothing);
    await tap(t, find.text('Change picture'));
    expect(find.text('Choose a photo').hitTestable(), findsOneWidget);
  });

  testWidgets('a tall own photo stays inside the card', (t) async {
    final dir = Directory.systemTemp.createTempSync('car_photo');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/tall.png');
    await t.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.red, BlendMode.src);
      final image = await recorder.endRecording().toImage(300, 900);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(png!.buffer.asUint8List());
      // Load it into the image cache, so the page has it at once.
      final loaded = Completer<void>();
      FileImage(file)
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener((_, _) => loaded.complete()));
      await loaded.future;
    });
    await page(t, {
      ...aqua,
      'carImagePath': file.path,
    }, size: const Size(600, 1000));
    expect(find.byType(CarTurner), findsNothing);
    final car = t.getRect(find.byType(CarView));
    expect(car.height / car.width, closeTo(3, 0.1));
    // No taller than the built-in car would be.
    expect(car.height, lessThan(600 / CarTurner.pictureShape));
    expect(car.bottom, lessThan(t.getRect(find.text('CAB-1234')).top));
  });

  testWidgets('the car sits above the tiles on a narrow screen', (t) async {
    await page(t, aqua, size: const Size(600, 1000));
    expect(
      t.getRect(find.byType(CarView)).bottom,
      lessThan(t.getRect(find.text('Brand')).top),
    );
    await page(t, aqua);
    expect(
      t.getRect(find.byType(CarView)).right,
      lessThan(t.getRect(find.text('Brand')).left),
    );
  });

  // An overflow fails the test by itself.
  for (final size in const [Size(1029, 480), Size(800, 480), Size(400, 800)]) {
    testWidgets('long names and large text fit at $size', (t) async {
      await page(
        t,
        {
          ...aqua,
          'carBrand': 'Mercedes-Benz Commercial Vehicles',
          'carModelName': 'Sprinter 316 CDI Long Wheelbase High Roof',
          'engineSize': '2143 cc turbo diesel',
          'carPlate': 'WP CAB-1234 LONG PLATE',
        },
        size: size,
        textScale: 1.6,
      );
      expect(t.takeException(), isNull);
      for (final f in [find.byType(InkWell), find.byType(IconButton)]) {
        for (final e
            in find
                .descendant(of: find.byType(CarProfileCard), matching: f)
                .evaluate()) {
          if (e.widget is InkWell && (e.widget as InkWell).onTap == null) {
            continue;
          }
          expect(e.size!.height, greaterThanOrEqualTo(40));
        }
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
        'car_profile_$name',
        prefs: aqua,
        night: night,
        size: size,
        screen: const SettingsScreen(section: SettingsSection.car),
      );
    });
  }

  testWidgets('screenshot of the year list', (t) async {
    await page(t, aqua);
    await tap(t, find.text('Year'));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/car_profile_year.png'),
    );
  });
}
