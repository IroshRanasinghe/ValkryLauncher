// More than one built-in car: the list, the choice, and drawing a car that
// has only a grey photo, its paint mask and its wheels measured.
import 'package:car_launcher/screens/settings_sheet.dart';
import 'package:car_launcher/services/car_list.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/car_lamps.dart';
import 'package:car_launcher/widgets/car_view.dart';
import 'package:car_launcher/widgets/photo_wheels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A car with nothing but what every car must have. It borrows the Aqua's
/// pictures, so it can be drawn.
const plain = ListedCar(
  id: 'test_plain',
  brand: 'Test',
  model: 'Plain',
  from: 2010,
  to: 2015,
  folder: 'assets/cars/aqua_photo',
  wheels: [0.16, 0.8, 0.057, 0.81, 0.8, 0.057],
  paints: {'white': 'Pearl white', 'red': 'Red'},
);

void main() {
  Future<AppSettings> settings([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues({
      for (final e in prefs.entries) 'flutter.${e.key}': e.value,
    });
    await AppSettings.load();
    return AppSettings.instance;
  }

  group('the chosen car', () {
    test('a paint chosen before there were other cars is the Aqua', () async {
      final s = await settings({'carPhoto': 'red'});
      expect(s.carPaint, aquaPaint('red'));
      expect(s.carPaint!.label, 'Super red V');
    });

    test('a car this version does not have shows no picture', () async {
      final s = await settings({'carPhoto': 'red', 'carId': 'not_here'});
      expect(s.carPaint, isNull);
      expect(s.hasCarPicture, isTrue); // so setup doesn't ask again
    });

    test('using a paint keeps the car and the accent colour', () async {
      final s = await settings();
      final white = builtInPaint(toyotaAqua.id, 'white')!;
      s.useCarPaint(white);
      expect(
        (s.carId, s.carPhoto, s.carColor),
        (toyotaAqua.id, 'white', white.color),
      );
    });
  });

  test('each car names its own paints', () {
    final paints = paintsOf(plain);
    expect(
      [for (final p in paints) (p.name, p.label)],
      [('white', 'Pearl white'), ('red', 'Red')],
    );
    expect(paints.first.color, aquaPaint('white')!.color);
    expect(paints.first == aquaPaint('white'), isFalse); // another car
    expect(paints.first.sides, [CarSide.right, CarSide.left]);
    expect(paints.first.turns, isFalse);
  });

  group('drawing a car without rims or lamps', () {
    Future<void> show(WidgetTester t, CarMotion motion) async {
      await settings();
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 600,
              child: CarView(
                color: Colors.white,
                night: true,
                lights: true,
                motion: motion,
                example: paintsOf(plain).first,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('parked: the photo, with no lamps', (t) async {
      await show(t, CarMotion.still);
      expect(find.byType(CarLamps), findsNothing);
      expect(find.byType(MovingPhoto), findsNothing);
    });

    testWidgets('driving: its wheels turn as on an own photo', (t) async {
      await show(t, const CarMotion(wheelAngle: 1, pitch: 0.01));
      expect(find.byType(MovingPhoto), findsOneWidget);
      expect(find.byType(CarLamps), findsNothing);
    });
  });

  testWidgets('no built-in car is offered to pick', (t) async {
    await settings();
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: CarModelPicker())),
    );
    for (final car in builtInCars) {
      expect(find.text(car.name), findsNothing);
    }
    expect(find.text('Remove car'), findsNothing);
  });

  testWidgets('the car the seller set up can be taken off', (t) async {
    final s = await settings({'carPhoto': 'grey'});
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: CarModelPicker())),
    );
    await t.tap(find.text('Remove car'));
    await t.pump();
    expect(s.carPaint, isNull);
    expect(find.text('Remove car'), findsNothing);
  });
}
