import '../widgets/car_view.dart';
import 'car_list.dart';
import 'settings.dart';

/// Shows the car from the buyer's licence file. Never replaces what the
/// driver has already chosen or typed.
void useBuyerCar(BuyerCar car) {
  final listed = builtInCars.where((c) => c.id == car.id).firstOrNull;
  if (listed == null) return; // a car this version doesn't have
  final s = AppSettings.instance;
  if (s.carName.isEmpty) {
    s.carBrand = listed.brand;
    s.carModelName = listed.model;
    if (s.carYear.isEmpty && car.year != null) s.carYear = '${car.year}';
  }
  final paint =
      builtInPaint(listed.id, car.paint) ?? paintsOf(listed).firstOrNull;
  if (s.hasCarPicture || paint == null) return;
  s.useCarPaint(paint);
}
