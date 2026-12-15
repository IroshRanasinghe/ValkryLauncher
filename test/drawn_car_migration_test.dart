import 'package:car_launcher/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'a driver who had a drawn red car now gets the red Aqua photo',
    () async {
      SharedPreferences.setMockInitialValues({
        'flutter.drawnCar': true,
        'flutter.carModel': 'sedan',
        'flutter.carColor': 0xFFC62828,
      });
      await AppSettings.load();
      final s = AppSettings.instance;
      expect(s.carPhoto, 'red');
      expect(s.hasCarPicture, isTrue);
      final p = await SharedPreferences.getInstance();
      expect(p.containsKey('drawnCar'), isFalse);
      expect(p.containsKey('carModel'), isFalse);
    },
  );

  test('a driver with no car picture keeps none', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    expect(AppSettings.instance.carPhoto, isNull);
  });

  test('a driver who already had a photo keeps it', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.drawnCar': false,
      'flutter.carPhoto': 'lime',
    });
    await AppSettings.load();
    expect(AppSettings.instance.carPhoto, 'lime');
  });
}
