import 'car_link.dart';
import 'settings.dart';
import 'trip_log.dart';

/// Litres left from fill-ups alone: tank size minus what has been used
/// since the last full tank (plus any part fills since). Pure, for tests.
double? litersLeftFromFills({
  required List<Refuel> fills,
  required double? odometer,
  required double tank,
  required double kmL,
}) {
  final sorted = [...fills]..sort((a, b) => a.date.compareTo(b.date));
  final lastFull = sorted.lastWhere(
    (f) => f.full && f.odometer != null,
    orElse: () => Refuel(date: DateTime(0), liters: 0, cost: 0),
  );
  if (lastFull.odometer == null || odometer == null || kmL <= 0) return null;
  final since = odometer - lastFull.odometer!;
  if (since < 0) return null;
  final topUps = sorted
      .where((f) => f.date.isAfter(lastFull.date))
      .fold(0.0, (a, f) => a + f.liters);
  return (tank + topUps - since / kmL).clamp(0, tank);
}

/// How far the car can go on what's in the tank.
class FuelRange {
  FuelRange._();

  /// km/L used for the estimate: real economy from fill-ups, else this
  /// trip's OBD figure, else a typical Aqua figure.
  static double get kmL {
    final real = TripLog.instance.economy.kmL;
    if (real != null) return real;
    final link = CarLink.instance;
    if (link.tripKmL != null && link.tripKm > 20) return link.tripKmL!;
    return 20;
  }

  /// Litres in the tank, and where the figure comes from.
  static (double, String)? get litersLeft {
    final s = AppSettings.instance;
    final pct = CarLink.instance.fuel;
    if (pct != null) return (pct / 100 * s.tankLiters, 'fuel gauge');
    final l = litersLeftFromFills(
      fills: TripLog.instance.refuels,
      odometer: s.odometerKm,
      tank: s.tankLiters.toDouble(),
      kmL: kmL,
    );
    return l == null ? null : (l, 'fill-ups');
  }

  static double? get rangeKm {
    final l = litersLeft;
    return l == null ? null : l.$1 * kmL;
  }

  static bool get low {
    final r = rangeKm, limit = AppSettings.instance.lowFuelKm;
    return r != null && limit > 0 && r < limit;
  }
}
