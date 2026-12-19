// A 3D car file from the seller: reading its car.txt, and showing the car
// from the folder it was unpacked into.
import 'dart:io';

import 'package:car_launcher/screens/settings_sheet.dart';
import 'package:car_launcher/services/car_list.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const info = '''Car Launcher 3D car
Name: Toyota Vitz
Year: 2015
Wheels: 0.1557 0.7959 0.0577 0.8018 0.7959 0.0577
Colour: #5f6368
''';

void main() {
  late Directory folder;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    folder = Directory.systemTemp.createTempSync('car3d_');
    File('${folder.path}/car.txt').writeAsStringSync(info);
  });

  tearDown(() => folder.deleteSync(recursive: true));

  group('car.txt', () {
    test('gives the car, its wheels and its colour', () {
      final car = fileCar('/cars/x', info)!;
      expect(car.id, fileCarId);
      expect(car.name, 'Toyota Vitz');
      expect(car.label, 'Toyota Vitz 2015');
      expect(car.wheels, [0.1557, 0.7959, 0.0577, 0.8018, 0.7959, 0.0577]);
      expect(car.colour, 0xff5f6368);
      expect(car.left, isTrue);
      expect(car.rims || car.lamps, isFalse);
    });

    test('its tyre to rim size, when the file has one', () {
      expect(fileCar('/x', info)!.tyre, isNull);
      final tall = info.replaceFirst('Colour:', 'Tyre: 1.877\nColour:');
      expect(fileCar('/x', tall)!.tyre, 1.877);
      final silly = info.replaceFirst('Colour:', 'Tyre: 9\nColour:');
      expect(fileCar('/x', silly)!.tyre, isNull);
    });

    test('a year is not needed', () {
      final car = fileCar('/x', info.replaceFirst('Year: 2015\n', ''))!;
      expect(car.label, 'Toyota Vitz');
    });

    test('anything else is not a car', () {
      expect(fileCar('/x', 'Licence key: abc'), isNull);
      expect(
        fileCar('/x', info.replaceFirst('Wheels: 0.1557', 'Wheels:')),
        isNull,
      );
      expect(
        fileCar('/x', info.replaceFirst('Name: Toyota Vitz', 'Name:')),
        isNull,
      );
    });
  });

  group('the car from a file', () {
    test('is shown, with its pictures from the folder', () {
      final s = AppSettings.instance;
      final paint = s.useCarFile(folder.path)!;
      expect(s.carPaint, paint);
      expect(s.carName, 'Toyota Vitz');
      expect(s.carYear, '2015');
      expect(paint.color, const Color(0xff5f6368));
      expect(paint.turns && paint.hasEnds, isTrue);
      expect(paint.curve, isNull, reason: 'never repainted');

      final side = paint.imageFor(CarSide.right) as FileImage;
      expect(side.file.path, '${folder.path}/grey.webp');
      final left = paint.imageFor(CarSide.left) as FileImage;
      expect(left.file.path, '${folder.path}/left.webp');
      final front = paint.imageFor(CarSide.front) as FileImage;
      expect(front.file.path, '${folder.path}/car_front.webp');
      final turned = paint.turnImage(45) as FileImage;
      expect(turned.file.path, '${folder.path}/car_turn/045.webp');
      expect(paint.turnImage(90), isNull);
      expect(paint.moveAsset(7), '${folder.path}/car_move/007.webp');
    });

    test('does not take over a name the driver typed', () {
      final s = AppSettings.instance
        ..carBrand = 'Honda'
        ..carModelName = 'Fit';
      s.useCarFile(folder.path);
      expect(s.carName, 'Honda Fit');
    });

    test('a folder without a car changes nothing', () {
      File('${folder.path}/car.txt').writeAsStringSync('hello');
      final s = AppSettings.instance;
      expect(s.useCarFile(folder.path), isNull);
      expect(s.carPaint, isNull);
    });

    testWidgets('has no colour choice, and can be removed', (tester) async {
      final s = AppSettings.instance..useCarFile(folder.path);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(children: [CarModelPicker(), CarPaintPicker()]),
          ),
        ),
      );
      expect(find.text('Gray metallic'), findsNothing);
      await tester.tap(find.text('Remove car'));
      await tester.pump();
      expect(s.carPaint, isNull);
    });

    testWidgets('the home screen car changes as soon as the car does', (
      tester,
    ) async {
      final s = AppSettings.instance..useCarPaint(aquaPaint('red')!);
      // Built once, as a home layout that doesn't listen to the settings.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CarStage(color: Colors.red, night: false)),
        ),
      );
      ImageProvider shown() =>
          tester.widget<Image>(find.byType(Image).first).image;
      expect(shown(), aquaPaint('red')!.imageFor(CarSide.right));

      s.useCarFile(folder.path);
      await tester.pump();
      expect(shown(), s.carPaint!.imageFor(CarSide.right));
    });
  });
}
