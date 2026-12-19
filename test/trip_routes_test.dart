import 'dart:convert';
import 'dart:math';

import 'package:car_launcher/screens/trips_screen.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/map_style.dart';
import 'package:car_launcher/services/place_names.dart';
import 'package:car_launcher/services/route_path.dart';
import 'package:car_launcher/services/route_store.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/speed_limits.dart';
import 'package:car_launcher/services/trip_log.dart';
import 'package:car_launcher/widgets/trip_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

Position pos(double lat, double lng, DateTime at) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: at,
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 15,
  speedAccuracy: 0,
);

void main() {
  setUpAll(() async {
    await loadFonts();
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    TripLog.instance.start(); // follows DriveTracker from here on
  });
  setUp(() => RouteStore.memory = {});

  test('encoded routes match the published example and survive damage', () {
    const line = [(38.5, -120.2), (40.7, -120.95), (43.252, -126.453)];
    const text = r'_p~iF~ps|U_ulLnnqC_mqNvxq`@';
    expect(encodeRoute(line), text);
    expect(decodeRoute(text), line);
    expect(decodeRoute(text.substring(0, 12)), hasLength(1));
    expect(decodeRoute(''), isEmpty);
  });

  test('a straight road needs two points, a corner is kept', () {
    final straight = [for (var i = 0; i < 100; i++) (6.9 + i * 0.0002, 79.9)];
    expect(simplifyRoute(straight), [straight.first, straight.last]);
    final corner = [
      ...straight,
      for (var i = 1; i < 100; i++) (straight.last.$1, 79.9 + i * 0.0002),
    ];
    expect(simplifyRoute(corner), hasLength(3));
  });

  test('the recorder skips weak positions, jitter and jumps', () {
    final t0 = DateTime(2026, 12, 17, 8);
    DateTime s(int n) => t0.add(Duration(seconds: n));
    final r = RouteRecorder()
      ..add(6.9, 79.9, 5, t0)
      ..add(6.90001, 79.9, 5, s(1)) // 1 m
      ..add(6.9003, 79.9, 90, s(2)) // weak
      ..add(7.5, 79.9, 5, s(3)) // 66 km away
      ..add(6.9003, 79.9, 5, s(4));
    expect(r.points, [(6.9, 79.9), (6.9003, 79.9)]);
  });

  // Field report (1.0.7, rk3326 head unit): a drive with no usable GPS fix
  // is saved every minute; the second save of an empty route threw
  // "RangeError (end): Invalid value: Not greater than or equal to 0: -1".
  test('an empty route can be saved again and again', () {
    final r = RouteRecorder();
    expect(r.encode(), '');
    expect(r.encode(), '');
    expect(r.encode(), '');
    final t0 = DateTime(2026, 12, 19, 1, 34);
    r
      ..add(6.9, 79.9, 5, t0)
      ..add(6.9003, 79.9, 5, t0.add(const Duration(seconds: 5)));
    expect(decodeRoute(r.encode()), [(6.9, 79.9), (6.9003, 79.9)]);
    expect(RouteRecorder('').encode(), '');
  });

  test('a long winding drive stays small and close to the road', () {
    final r = RouteRecorder();
    final road = [
      for (var i = 0; i < 6000; i++)
        (6.9 + i * 0.00013, 79.9 + sin(i / 60) * 0.004),
    ];
    for (final (i, p) in road.indexed) {
      r.add(p.$1, p.$2, 5, DateTime(2026).add(Duration(seconds: i)));
    }
    final saved = decodeRoute(r.encode());
    expect(r.encode().length, lessThan(12000));
    for (var i = 0; i < road.length; i += 50) {
      expect(distanceToLine(road[i].$1, road[i].$2, saved), lessThan(6));
    }
    expect(metersBetween(saved.last, road.last), lessThan(15));
  });

  test('a drive cut off with the ignition keeps its route and end', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    final start = DateTime(2026, 12, 17, 8);
    final open = Trip(
      start: start,
      end: start.add(const Duration(minutes: 10)),
      km: 4,
      seconds: 600,
      fromLat: 6.9,
      fromLng: 79.9,
      toLat: 6.92,
      toLng: 79.91,
    );
    const road = [(6.9, 79.9), (6.91, 79.9), (6.92, 79.91)];
    AppSettings.instance.setRaw(
      'tripCurrent',
      jsonEncode({...open.toJson(), 'route': encodeRoute(road)}),
    );
    final log = TripLog.instance..start();
    addTearDown(log.clearTrips);
    final saved = log.trips.single;
    expect(saved.toLat, 6.92);
    expect(decodeRoute((await RouteStore.route(saved.id))!), road);

    // Now a live one: it records, ends and is deleted with its route.
    final d = DriveTracker.instance..speedKmh = 54;
    for (var i = 0; i < 30; i++) {
      d.lastPosition = pos(
        6.9 + i * 0.00015,
        79.9,
        start.add(Duration(seconds: i)),
      );
      d.tripKm += 0.0166;
      d.setObdSpeed(54);
    }
    expect(log.currentRoute.length, greaterThan(20));
    log.finish();
    expect(log.trips, hasLength(2));
    final live = log.trips.first;
    expect(live.toLat, closeTo(6.90435, 1e-9));
    expect(decodeRoute((await RouteStore.route(live.id))!), hasLength(2));
    log.deleteTrip(live);
    await Future<void>.delayed(Duration.zero);
    expect(await RouteStore.route(live.id), isNull);
    d
      ..speedKmh = 0
      ..lastPosition = null;
  });

  test('backups carry the routes', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    await RouteStore.save(42, 'abc');
    final text = AppSettings.instance.exportJson(
      routes: await RouteStore.export([42, 43]),
    );
    RouteStore.memory = {};
    expect(await AppSettings.instance.importJson(text), isTrue);
    expect(await RouteStore.route(42), 'abc');
    expect(AppSettings.instance.raw('_routes'), isNull);
  });

  test('place names are rounded, looked up once and kept', () async {
    final asked = <Uri>[];
    PlaceNames.online = true;
    PlaceNames.client = MockClient((r) async {
      asked.add(r.url);
      return http.Response(
        jsonEncode({
          'address': {'suburb': 'Nugegoda', 'city': 'Colombo'},
        }),
        200,
      );
    });
    addTearDown(() {
      PlaceNames.online = false;
      PlaceNames.client = null;
    });
    final n = PlaceNames.instance;
    expect(n.of(6.87234, 79.88891), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(n.of(6.87234, 79.88891), 'Nugegoda');
    expect(n.of(null, 79.9), isNull);
    expect(asked.single.queryParameters['lat'], '6.872');
    expect((await RouteStore.names()).values, ['Nugegoda']);
  });

  final day = DateTime(2026, 12, 16, 8);
  Trip drive(int n, {bool end = true}) => Trip(
    start: day.subtract(Duration(days: n)),
    end: day.subtract(Duration(days: n, minutes: -35)),
    km: 14.2,
    seconds: 2100,
    maxKmh: 72,
    fromLat: 6.872,
    fromLng: 79.889,
    toLat: end ? 6.934 + n * 0.01 : null,
    toLng: end ? 79.85 + n * 0.02 : null,
    score: 88,
  );
  final trips = [drive(0), drive(1), drive(2, end: false)];
  Future<void> setUpDrives() async {
    RouteStore.memory = {
      'route_${trips[0].id}': encodeRoute([
        for (var i = 0; i <= 30; i++)
          (6.872 + i * 0.062 / 30, 79.889 - i * 0.0013 + sin(i / 3) * 0.004),
      ]),
    };
    TripLog.instance.load();
  }

  final prefs = {
    'trips': jsonEncode([for (final t in trips) t.toJson()]),
  };

  testWidgets('trips with the route on the map', (t) async {
    await shoot(
      t,
      'trips_route',
      prefs: prefs,
      screen: const TripsScreen(),
      before: setUpDrives,
    );
  });

  testWidgets('full screen route', (t) async {
    await shoot(
      t,
      'trips_route_full',
      night: false,
      prefs: prefs,
      screen: TripMapScreen(trip: trips[0]),
      before: setUpDrives,
    );
  });

  testWidgets('no drives yet', (t) async {
    await shoot(
      t,
      'trips_empty',
      prefs: {},
      screen: const TripsScreen(),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('tapping a place shows the path driven there', (t) async {
    SharedPreferences.setMockInitialValues(
      prefs.map((k, v) => MapEntry('flutter.$k', v)),
    );
    await AppSettings.load();
    await setUpDrives();
    t.view.physicalSize = const Size(3088, 1440);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: TripsScreen()));
    await t.pumpAndSettle();
    expect(find.byType(TripMap), findsNothing);
    List<Polyline> lines() =>
        t.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines;

    Future<void> open(String day) async {
      await t.scrollUntilVisible(find.textContaining(day), 60);
      await t.tap(find.textContaining(day));
      await t.pumpAndSettle();
      expect(find.byType(TripMapScreen), findsOneWidget);
    }

    Future<void> close() async {
      await t.tap(find.byIcon(Icons.close_rounded).last);
      await t.pumpAndSettle();
    }

    await open('16 Dec');
    // Exactly the recorded points, then the parking spot.
    final saved = decodeRoute((await RouteStore.route(trips[0].id))!);
    expect(lines().single.points, hasLength(saved.length + 1));
    expect([
      for (final p in lines().single.points.take(saved.length))
        (p.latitude, p.longitude),
    ], saved);
    await close();
    await open('15 Dec');
    expect(lines().single.points, hasLength(2));
    expect(find.textContaining('Path not recorded'), findsOneWidget);
    await close();
    await open('14 Dec');
    expect(lines(), isEmpty);
    expect(find.textContaining('Only the start'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the route of the drive in progress grows', (t) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    final log = TripLog.instance..load();
    final d = DriveTracker.instance;
    var n = 0;
    void go(int steps) {
      for (var i = 0; i < steps; i++, n++) {
        // Zigzag, so no point is simplified away.
        d.lastPosition = pos(
          6.9 + n * 0.0003,
          79.9 + (n.isEven ? 0 : 0.0005),
          DateTime(2026, 12, 17, 9).add(Duration(seconds: n * 2)),
        );
        d.tripKm += 0.06;
        d.setObdSpeed(54);
      }
    }

    go(10);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('car_launcher/extra'),
      (call) async => null, // no Google Maps
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TripMap(trip: log.current!)),
      ),
    );
    await t.pumpAndSettle();
    int points() => t
        .widget<PolylineLayer>(find.byType(PolylineLayer))
        .polylines
        .single
        .points
        .length;
    final before = points();
    // Opens on the whole route, not just its start.
    final camera = MapCamera.of(t.element(find.byType(MarkerLayer)));
    for (final p in log.currentRoute) {
      expect(camera.visibleBounds.contains(LatLng(p.$1, p.$2)), isTrue);
    }
    go(10);
    await t.pump(const Duration(seconds: 5));
    await t.pump();
    expect(points(), before + 10);
    go(5);
    log.finish();
    await t.pump();
    await t.pump();
    expect(points(), before + 15);
    await t.pumpWidget(const SizedBox());
    log.clearTrips();
    d
      ..speedKmh = 0
      ..lastPosition = null;
  });

  test(
    'Auto is Silver by day and Carbon at night; unknown means Auto',
    () async {
      SharedPreferences.setMockInitialValues({'flutter.mapStyle': 'gone'});
      await AppSettings.load();
      expect(AppSettings.instance.mapStyle, MapStyle.auto);
      expect(MapStyle.auto.resolve(Brightness.light), MapStyle.silver);
      expect(MapStyle.auto.resolve(Brightness.dark), MapStyle.carbon);
      expect(MapStyle.mint.resolve(Brightness.dark), MapStyle.mint);
      AppSettings.instance.mapStyle = MapStyle.neon;
      await AppSettings.load();
      expect(AppSettings.instance.mapStyle, MapStyle.neon);
    },
  );

  testWidgets('the map style is chosen on the map', (t) async {
    SharedPreferences.setMockInitialValues(
      prefs.map((k, v) => MapEntry('flutter.$k', v)),
    );
    await AppSettings.load();
    await setUpDrives();
    t.view.physicalSize = const Size(3088, 1440);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: TripMapScreen(trip: trips[0])));
    await t.pumpAndSettle();
    Color route() => t
        .widget<PolylineLayer>(find.byType(PolylineLayer))
        .polylines
        .single
        .color;
    expect(route(), MapStyle.silver.route); // Auto, by day
    for (final m in [MapStyle.midnight, MapStyle.forest]) {
      await t.tap(find.byTooltip('Map style'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(m.label));
      await t.pumpAndSettle();
      await t.tap(find.text(m.label));
      await t.pumpAndSettle();
      expect(AppSettings.instance.mapStyle, m);
      expect(route(), m.route);
    }
    await t.pumpWidget(const SizedBox());
  });
}
