import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// What to look for, as an OpenStreetMap filter.
enum PlaceKind {
  fuel('Fuel', 'petrol station', '["amenity"="fuel"]'),
  parking('Parking', 'parking', '["amenity"="parking"]["access"!="private"]'),
  food('Food', 'restaurant', '["amenity"~"^(restaurant|fast_food|cafe)\$"]'),
  atm('ATM', 'ATM', '["amenity"~"^(atm|bank)\$"]'),
  garage('Garage', 'car repair', '["shop"~"^(car_repair|tyres)\$"]'),
  charging('EV charging', 'ev charging', '["amenity"="charging_station"]'),
  health('Hospital', 'hospital', '["amenity"~"^(hospital|clinic|pharmacy)\$"]');

  const PlaceKind(this.label, this.search, this.filter);
  final String label;

  /// Words for the maps app when the list can't help.
  final String search;
  final String filter;
}

class NearbyPlace {
  const NearbyPlace(this.name, this.detail, this.lat, this.lng, this.meters);

  final String name, detail;
  final double lat, lng, meters;
}

/// Reads an Overpass answer, nearest first.
List<NearbyPlace> parsePlaces(
  String body,
  PlaceKind kind,
  double lat,
  double lng,
) {
  final out = <NearbyPlace>[];
  for (final e
      in (jsonDecode(body)['elements'] as List).cast<Map<String, dynamic>>()) {
    // Buildings and car parks are areas: their middle is in "center".
    final at = (e['center'] ?? e) as Map<String, dynamic>;
    final a = (at['lat'] as num?)?.toDouble();
    final o = (at['lon'] as num?)?.toDouble();
    if (a == null || o == null) continue;
    final tags = (e['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = tags['name:en'] ?? tags['name'] ?? tags['brand'];
    out.add(
      NearbyPlace(
        '${name ?? tags['operator'] ?? kind.label}',
        [
          if (name != null && tags['brand'] != null && tags['brand'] != name)
            tags['brand'],
          tags['addr:street'],
          tags['opening_hours'] == '24/7' ? 'Open 24 hours' : null,
        ].nonNulls.join(' · '),
        a,
        o,
        Geolocator.distanceBetween(lat, lng, a, o),
      ),
    );
  }
  return out..sort((a, b) => a.meters.compareTo(b.meters));
}

/// Looks further and further out until there is a choice. Throws when
/// offline or the map server is busy.
Future<List<NearbyPlace>> findNearby(
  PlaceKind kind,
  double lat,
  double lng, {
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    var found = <NearbyPlace>[];
    for (final radius in const [3000, 10000, 30000]) {
      final q =
          '[out:json][timeout:12];'
          'nwr(around:$radius,$lat,$lng)${kind.filter};out center tags 400;';
      final r = await c
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            headers: {'User-Agent': 'CarLauncher/1.0'},
            body: {'data': q},
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      found = parsePlaces(utf8.decode(r.bodyBytes), kind, lat, lng);
      if (found.length >= 5) break;
    }
    return found.take(40).toList();
  } finally {
    if (client == null) c.close();
  }
}
