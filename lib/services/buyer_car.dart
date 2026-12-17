import 'package:flutter/services.dart';

import '../widgets/car_view.dart';
import 'car_list.dart';
import 'settings.dart';

/// Shows the car from the buyer's licence file. Never replaces what the
/// driver has already chosen or typed.
Future<void> useBuyerCar(BuyerCar car) async {
  final cars = ListedCar.parse(
    await rootBundle.loadString('assets/cars/cars.json'),
  );
  final listed = cars.where((c) => c.id == car.id).firstOrNull;
  if (listed == null) return; // a car this version doesn't know
  final s = AppSettings.instance;
  if (s.carName.isEmpty) {
    s.carBrand = listed.brand;
    s.carModelName = listed.model;
    if (s.carYear.isEmpty && car.year != null) s.carYear = '${car.year}';
  }
  final paint = aquaPaint(car.paint) ?? aquaPaint(listed.paints.first);
  if (s.hasCarPicture || paint == null) return;
  s.carColor = paint.color;
  s.carPhoto = paint.name;
}
