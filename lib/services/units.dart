import 'package:intl/intl.dart';

import 'settings.dart';

/// Kilometres or miles, for everything shown on screen. The app itself
/// always counts in km and km/h; only text and typed numbers go through here.
class Units {
  Units._();

  static const kmPerMile = 1.609344;

  static bool get miles => AppSettings.instance.miles;

  static String get speedUnit => miles ? 'mph' : 'km/h';
  static String get distanceUnit => miles ? 'mi' : 'km';
  static String get economyUnit => miles ? 'mi/L' : 'km/L';

  /// km (or km/h, or km/L) as the number to show.
  static double show(num km) => miles ? km / kmPerMile : km.toDouble();

  /// A number typed in the chosen unit, as km.
  static double toKm(num shown) => miles ? shown * kmPerMile : shown.toDouble();

  static String speedNumber(num kmh) => '${show(kmh).round()}';
  static String speed(num kmh) => '${speedNumber(kmh)} $speedUnit';

  static String distance(num km, {int digits = 1}) =>
      '${show(km).toStringAsFixed(digits)} $distanceUnit';

  /// Whole number with thousands separators, for odometers.
  static String longDistance(num km) =>
      '${NumberFormat.decimalPattern().format(show(km).round())} '
      '$distanceUnit';

  static String economy(num kmL) =>
      '${show(kmL).toStringAsFixed(1)} $economyUnit';

  /// Cost per km as cost per km or mile.
  static double perDistance(double perKm) => miles ? perKm * kmPerMile : perKm;

  /// Top of a speed dial that ends at [kmh] in km/h: a round mph number.
  static double dialMax(double kmh) =>
      miles ? (kmh / kmPerMile / 20).ceil() * 20 : kmh;

  /// Choices for a setting kept in km or km/h: round numbers in the chosen
  /// unit, plus the [current] value when it is none of them.
  static List<int> choices(List<int> km, List<int> mi, int current) {
    final list = miles ? [for (final m in mi) toKm(m).round()] : [...km];
    if (!list.contains(current)) {
      list
        ..add(current)
        ..sort();
    }
    return list;
  }
}
