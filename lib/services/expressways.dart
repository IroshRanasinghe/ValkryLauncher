import 'package:geolocator/geolocator.dart';

/// A place to get on or off an expressway.
class Interchange {
  const Interchange(this.name, this.lat, this.lng, {this.near, this.note});

  /// Where two expressways meet, with no way in from an ordinary road.
  const Interchange.junction(this.name, {this.note})
    : lat = null,
      lng = null,
      near = null;

  final String name;

  /// Where the entry ramp leaves the ordinary road. Not the toll booth: that
  /// can be on the exit side, and would send the driver the wrong way round.
  final double? lat, lng;

  /// The better-known town this exit serves, when the name doesn't say it.
  final String? near;
  final String? note;

  bool get canNavigate => lat != null && lng != null;

  /// For the navigation app, as "latitude,longitude".
  String get query => '$lat,$lng';

  /// Straight-line distance in km.
  double kmFrom(double fromLat, double fromLng) =>
      Geolocator.distanceBetween(fromLat, fromLng, lat!, lng!) / 1000;
}

class Expressway {
  const Expressway(this.code, this.name, this.interchanges);

  final String code;
  final String name;

  /// In road order: the first is where it starts, the last where it ends.
  final List<Interchange> interchanges;
}

const _kottawa = Interchange('Kottawa', 6.83853, 79.98023, near: 'Makumbura');
const _andarawewa = Interchange('Andarawewa', 6.28973, 81.08506);

/// Sri Lanka's expressways that are open to the public, checked in December
/// 2026 (positions © OpenStreetMap contributors).
///
/// Left out on purpose: Central Expressway Kadawatha–Mirigama and Pothuhera
/// (not open yet), the Port Access Elevated Highway (port permits only) and
/// Godagama (replaced by Palatuwa).
const expressways = [
  Expressway('E01', 'Southern', [
    _kottawa,
    Interchange('Kahathuduwa', 6.78389, 79.98081, near: 'Horana'),
    Interchange('Gelanigama', 6.71903, 80.00306, near: 'Panadura'),
    Interchange('Dodangoda', 6.54163, 80.04387, near: 'Kalutara'),
    Interchange('Welipenna', 6.4529, 80.08937, near: 'Aluthgama'),
    Interchange('Kurundugahahetekma', 6.27429, 80.1378, near: 'Ambalangoda'),
    Interchange('Baddegama', 6.18077, 80.19463, near: 'Hikkaduwa'),
    Interchange('Pinnaduwa', 6.06155, 80.26117, near: 'Galle'),
    Interchange('Imaduwa', 6.03486, 80.36352, near: 'Habaraduwa'),
    Interchange('Kokmaduwa', 6.02147, 80.43341, near: 'Weligama'),
    Interchange('Palatuwa', 5.9963, 80.51929, near: 'Matara'),
    Interchange('Kapuduwa', 6.00375, 80.5643, near: 'Thihagoda'),
    Interchange('Aparekka', 6.01084, 80.60559, near: 'Yatiyana'),
    Interchange('Beliatta', 6.06598, 80.7316),
    Interchange(
      'Bedigama',
      6.09944,
      80.78219,
      near: 'Tangalle',
      note: 'Get on towards Matara only',
    ),
    Interchange('Kasagala', 6.12989, 80.81881, near: 'Ranna'),
    Interchange('Angunukolapelessa', 6.18724, 80.87668),
    Interchange('Barawakumbuka', 6.23444, 80.9305, near: 'Embilipitiya'),
    Interchange('Sooriyawewa', 6.27276, 81.00925),
    _andarawewa,
    Interchange('Mattala', 6.30151, 81.1126, near: 'Airport'),
  ]),
  Expressway('E02', 'Outer Circular', [
    _kottawa,
    Interchange('Athurugiriya', 6.88404, 79.9743, near: 'Malabe'),
    Interchange(
      'Kothalawala',
      6.92455,
      79.97838,
      note: 'Get on towards Kottawa only',
    ),
    Interchange('Kaduwela', 6.93613, 79.97191, near: 'Biyagama'),
    Interchange('Kadawatha', 7.00461, 79.96349),
    Interchange.junction(
      'Kerawalapitiya',
      note: 'Joins the Katunayake Expressway',
    ),
  ]),
  Expressway('E03', 'Katunayake', [
    Interchange('New Kelani Bridge', 6.94448, 79.8782, near: 'Colombo'),
    Interchange('Peliyagoda', 6.96812, 79.89149, near: 'Wattala'),
    Interchange.junction(
      'Kerawalapitiya',
      note: 'Joins the Outer Circular Expressway',
    ),
    Interchange('Ja-Ela', 7.08162, 79.87675),
    Interchange('Katunayake', 7.15632, 79.87128, near: 'Airport'),
  ]),
  Expressway('E04', 'Central', [
    Interchange('Mirigama', 7.25942, 80.13638),
    Interchange('Nakalagamuwa', 7.39135, 80.21987, near: 'Narammala'),
    Interchange('Dambokka', 7.45185, 80.34519, near: 'Boyagane'),
    Interchange('Kurunegala', 7.47614, 80.3784),
    Interchange('Yaggapitiya', 7.49756, 80.38336),
  ]),
  Expressway('E06', 'Hambantota', [
    _andarawewa,
    Interchange('Hambantota', 6.15565, 81.09445, near: 'Port'),
  ]),
];

/// The expressways an interchange is on, such as "E01 / E02".
String expresswayCodes(Interchange i) => [
  for (final e in expressways)
    if (e.interchanges.contains(i)) e.code,
].join(' / ');

/// Every entrance once, the closest first.
List<(Interchange, double)> nearestInterchanges(double lat, double lng) {
  final all = {
    for (final e in expressways)
      for (final i in e.interchanges)
        if (i.canNavigate) i,
  };
  return [for (final i in all) (i, i.kmFrom(lat, lng))]
    ..sort((a, b) => a.$2.compareTo(b.$2));
}
