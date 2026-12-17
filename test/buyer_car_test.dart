// The buyer's car inside a licence file.
import 'dart:convert';
import 'dart:io';

import 'package:car_launcher/screens/licence_screen.dart';
import 'package:car_launcher/services/buyer_car.dart';
import 'package:car_launcher/services/car_list.dart';
import 'package:car_launcher/services/licence.dart';
import 'package:car_launcher/services/licence_code.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Made only for these tests.
final private = base64Url.encode(List.generate(32, (i) => i));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cars = ListedCar.parse(
    File('assets/cars/cars.json').readAsStringSync(),
  );
  const aqua = 'toyota_aqua_2011';

  Future<AppSettings> settings([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues({
      for (final e in prefs.entries) 'flutter.${e.key}': e.value,
    });
    await AppSettings.load();
    return AppSettings.instance;
  }

  test('the list offers exactly the paints the launcher has', () {
    expect(cars.single.id, aqua);
    expect(cars.single.paints, [for (final p in aquaPaints) p.name]);
  });

  group('what the seller types', () {
    BuyerCar find(String s) => BuyerCar.find(s, cars);

    test('is found in any order and case', () {
      for (final s in ['Toyota Aqua 2012 white', 'WHITE aqua, 2012']) {
        final c = find(s);
        expect((c.id, c.year, c.paint), (aqua, 2012, 'white'));
      }
      expect(find('aqua 2021 Gray').paint, 'grey');
    });

    test('says what is missing or not in the list', () {
      Matcher says(String s) => throwsA(
        isA<FormatException>().having((e) => e.message, 'message', contains(s)),
      );
      expect(() => find('Toyota Vitz 2012 red'), says('not in the list'));
      expect(() => find('Toyota Aqua white'), says('year'));
      expect(() => find('Toyota Aqua 2005 white'), says('2005'));
      expect(() => find('Toyota Aqua 2012'), says('colour'));
    });

    test('finds the shape of the year, and models of two words', () {
      const two = [
        ListedCar(
          id: 'r1',
          brand: 'Suzuki',
          model: 'Wagon R',
          from: 2012,
          to: 2016,
          paints: ['white'],
        ),
        ListedCar(
          id: 'r2',
          brand: 'Suzuki',
          model: 'Wagon R',
          from: 2017,
          to: 2025,
          paints: ['white'],
        ),
      ];
      expect(BuyerCar.find('suzuki wagon r 2016 white', two).id, 'r1');
      expect(BuyerCar.find('suzuki wagon r 2017 white', two).id, 'r2');
    });
  });

  group('the licence file', () {
    test('gives back the key and the car, also with Windows lines', () async {
      final key = await licenceKeyFor(unitCodeFor('unit-a'), private);
      const car = BuyerCar(id: aqua, year: 2012, paint: 'white');
      final text = LicenceFile(groupCode(key), car).write();
      for (final t in [text, text.replaceAll('\n', '\r\n')]) {
        final f = LicenceFile.read(t);
        expect(cleanCode(f.key), key);
        expect((f.car?.id, f.car?.year, f.car?.paint), (aqua, 2012, 'white'));
      }
    });

    test('without a car is the same as it always was', () async {
      final key = groupCode(await licenceKeyFor(unitCodeFor('u'), private));
      expect(LicenceFile(key, null).write(), '$key\n');
      expect(LicenceFile.read('$key\n').car, isNull);
    });
  });

  group('the buyer\'s car', () {
    const car = BuyerCar(id: aqua, year: 2012, paint: 'white');

    test('is shown with its name, year and colour', () async {
      final s = await settings();
      await useBuyerCar(car);
      expect((s.carName, s.carYear), ('Toyota Aqua', '2012'));
      expect((s.carPhoto, s.carColor), ('white', aquaPaint('white')!.color));
    });

    test('does not replace a car the driver already has', () async {
      final s = await settings({
        'carPhoto': 'red',
        'carBrand': 'Honda',
        'carModelName': 'Fit',
      });
      await useBuyerCar(car);
      expect((s.carPhoto, s.carName, s.carYear), ('red', 'Honda Fit', ''));
    });

    test('that this version does not know changes nothing', () async {
      final s = await settings();
      await useBuyerCar(const BuyerCar(id: 'toyota_vitz_2010', year: 2012));
      expect((s.hasCarPicture, s.carName), (false, ''));
    });
  });

  for (final over in [false, true]) {
    testWidgets('one file unlocks and shows the car, trial over: $over', (
      t,
    ) async {
      final l = Licence.instance;
      var now = DateTime(2026, 12, 20);
      final s = (await t.runAsync(settings))!;
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(
        const MethodChannel('car_launcher/more'),
        (c) async => c.method == 'unitId' ? 'unit-a' : null,
      );
      l.setUpForTest(publicKey: await publicKeyOf(private), now: () => now);
      addTearDown(() => l.setUpForTest(publicKey: '', now: DateTime.now));
      await l.load();
      if (over) {
        now = now.add(const Duration(days: 8));
        await l.carStarted();
      }
      expect(l.locked, over);
      final file = LicenceFile(
        groupCode(await licenceKeyFor(l.unitCode, private)),
        const BuyerCar(id: aqua, year: 2012, paint: 'white'),
      ).write();
      m.setMockMethodCallHandler(
        const MethodChannel('car_launcher/extra'),
        (c) async => c.method == 'openDocument' ? file : null,
      );
      // As in the launcher, where the key closes this screen at once.
      await t.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: l,
            builder: (_, _) =>
                l.licensed ? const Text('home') : const LicenceScreen(),
          ),
        ),
      );
      await t.tap(find.text('Open key file'));
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      expect(find.text('home'), findsOneWidget);
      expect(
        (s.carPhoto, s.carName, s.carYear),
        ('white', 'Toyota Aqua', '2012'),
      );
      expect(t.takeException(), isNull);
    });
  }
}
