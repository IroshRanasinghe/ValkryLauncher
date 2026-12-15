// Trips & fuel, phone, hybrid, quick panel, papers and road limits.
import 'dart:convert';

import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/hybrid_screen.dart';
import 'package:car_launcher/screens/phone_screen.dart';
import 'package:car_launcher/screens/quick_panel.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/trips_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/speed_limits.dart';
import 'package:car_launcher/services/trip_log.dart';
import 'package:car_launcher/services/voice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

String _trips() {
  final now = DateTime.now();
  final out = <Map<String, Object?>>[];
  for (var i = 0; i < 6; i++) {
    final s = now.subtract(Duration(days: i, hours: 2 + i));
    out.add(
      Trip(
        start: s,
        end: s.add(Duration(minutes: 25 + i * 7)),
        km: 8.4 + i * 5.3,
        seconds: (22 + i * 6) * 60,
        maxKmh: 62 + i * 9,
        liters: i.isEven ? 0.31 + i * 0.12 : 0,
        evKm: 3.1 + i,
      ).toJson(),
    );
  }
  return jsonEncode(out);
}

String _refuels() {
  final now = DateTime.now();
  return jsonEncode([
    Refuel(
      date: now.subtract(const Duration(days: 40)),
      liters: 30,
      cost: 9150,
      odometer: 84200,
    ).toJson(),
    Refuel(
      date: now.subtract(const Duration(days: 21)),
      liters: 24.5,
      cost: 7470,
      odometer: 84790,
    ).toJson(),
    Refuel(
      date: now.subtract(const Duration(days: 3)),
      liters: 26.2,
      cost: 8120,
      odometer: 85420,
    ).toJson(),
  ]);
}

void main() {
  setUpAll(loadFonts);

  group('voice', () {
    test('navigation', () {
      expect((parseVoice('Navigate home') as NavigateTo).place, 'home');
      expect(
        (parseVoice('take me to work please') as NavigateTo).place,
        'work',
      );
      expect(
        (parseVoice('directions to Kandy City Centre') as NavigateTo).place,
        'kandy city centre',
      );
      expect((parseVoice('go home') as NavigateTo).place, 'home');
    });
    test('calls, apps, media', () {
      expect((parseVoice('Call Amma') as CallSomeone).who, 'amma');
      expect((parseVoice('open Google Maps') as OpenApp).name, 'google maps');
      expect((parseVoice('play Hiru FM') as PlaySomething).what, 'hiru fm');
      expect((parseVoice('next song') as MediaKey).key, 'next');
      expect((parseVoice('pause the music') as MediaKey).key, 'pause');
      expect((parseVoice('play') as MediaKey).key, 'play');
      expect((parseVoice('volume up') as Volume).change, 1);
      expect(parseVoice('where did I park'), isA<FindCar>());
      expect(parseVoice('night mode'), isA<SetTheme>());
      expect(parseVoice('what is the speed limit'), isA<SayLimit>());
      expect(parseVoice('banana'), isNull);
    });
    test('name matching', () {
      final names = ['Amal Perera', 'Amma', 'Nimal'];
      expect(bestMatch(names, (n) => n, 'amma'), 'Amma');
      expect(bestMatch(names, (n) => n, 'perera'), 'Amal Perera');
      expect(bestMatch(names, (n) => n, 'xyz'), isNull);
    });
  });

  test('real fuel economy from full fills', () {
    final d = DateTime(2026);
    final e = fuelEconomy([
      Refuel(date: d, liters: 30, cost: 9000, odometer: 1000),
      Refuel(
        date: d.add(const Duration(days: 5)),
        liters: 10,
        cost: 3000,
        odometer: 1200,
        full: false,
      ),
      Refuel(
        date: d.add(const Duration(days: 9)),
        liters: 20,
        cost: 6000,
        odometer: 1600,
      ),
    ]);
    expect(e.km, 600);
    expect(e.kmL, closeTo(20, 0.01)); // 600 km / (10 + 20) L
    expect(e.costPerKm, closeTo(15, 0.01));
    expect(
      fuelEconomy([Refuel(date: d, liters: 20, cost: 1, odometer: 5)]).kmL,
      isNull,
    );
  });

  test('speed limit tags', () {
    expect(parseMaxspeed('60'), 60);
    expect(parseMaxspeed('30 mph'), 48);
    expect(parseMaxspeed('LK:urban'), 50);
    expect(parseMaxspeed(null, highway: 'motorway'), 100);
    expect(parseMaxspeed(null, highway: 'residential'), isNull);
    final d = distanceToLine(6.9, 79.86, [(6.9, 79.859), (6.9, 79.861)]);
    expect(d, lessThan(1));
    expect(
      distanceToLine(6.9001, 79.86, [(6.9, 79.859), (6.9, 79.861)]),
      closeTo(11, 1.5),
    );
  });

  test('hybrid battery reply', () {
    expect(
      CarLink.decodeHybrid('6101 80 12', byte: 0, scale: 100 / 255),
      closeTo(50.2, 0.1),
    );
    expect(CarLink.decodeHybrid('610164', byte: 0, scale: 1), 100);
    expect(CarLink.decodeHybrid('NO DATA', byte: 0, scale: 1), isNull);
  });

  test('papers due', () async {
    final now = DateTime(2026, 12, 5);
    SharedPreferences.setMockInitialValues({
      'flutter.paper_insurance': DateTime(2026, 12, 17).millisecondsSinceEpoch,
      'flutter.paper_licence': DateTime(2026, 11, 30).millisecondsSinceEpoch,
      'flutter.paper_emission': DateTime(2027, 6, 1).millisecondsSinceEpoch,
    });
    await AppSettings.load();
    final s = AppSettings.instance;
    expect(s.paperDaysLeft(papers[2], now), 12);
    expect([for (final p in s.papersDue(now)) p.id], ['licence', 'insurance']);
  });

  testWidgets('trips', (t) async {
    await shoot(
      t,
      'trips',
      prefs: {'trips': _trips()},
      screen: const TripsScreen(),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('fuel log', (t) async {
    await shoot(
      t,
      'trips_fuel',
      prefs: {'refuels': _refuels()},
      screen: const TripsScreen(tab: TripsTab.fuel),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('parked car', (t) async {
    await shoot(
      t,
      'trips_parked',
      night: false,
      prefs: {
        'parked': jsonEncode(
          ParkedSpot(
            6.92710,
            79.86120,
            DateTime.now().subtract(const Duration(minutes: 47)),
          ).toJson(),
        ),
      },
      screen: const TripsScreen(tab: TripsTab.parked),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('phone favourites', (t) async {
    await shoot(
      t,
      'phone',
      prefs: {
        'phoneFavourites': jsonEncode([
          {'name': 'Amma', 'number': '077 123 4567'},
          {'name': 'Kasun Perera', 'number': '071 987 6543'},
          {'name': 'Office', 'number': '011 234 5678'},
          {'name': 'Nimali', 'number': '076 555 1212'},
        ]),
      },
      screen: const PhoneScreen(),
    );
  });

  testWidgets('phone recents', (t) async {
    await shoot(t, 'phone_recents', prefs: {}, screen: const PhoneScreen());
  });

  testWidgets('hybrid', (t) async {
    await shoot(
      t,
      'hybrid',
      prefs: {'carLinkSource': 'simulate'},
      screen: const HybridScreen(),
      before: () => CarLink.instance.restart(),
    );
  });

  testWidgets('quick panel', (t) async {
    await shoot(
      t,
      'quick_panel',
      prefs: {'homeAddress': 'Nugegoda'},
      screen: const Stack(
        children: [
          HomeScreen(night: true),
          ModalBarrier(color: Colors.black54),
          Align(alignment: Alignment.topCenter, child: QuickPanel()),
        ],
      ),
    );
  });

  testWidgets('home with papers and hybrid chips', (t) async {
    final now = DateTime.now();
    await shoot(
      t,
      'home_papers',
      prefs: {
        'layout': 'classic',
        'carLinkSource': 'simulate',
        'homeCarData': true,
        'paper_insurance': now
            .add(const Duration(days: 12))
            .millisecondsSinceEpoch,
      },
      before: () => CarLink.instance.restart(),
    );
  });

  testWidgets('road limit on the dial', (t) async {
    await shoot(
      t,
      'home_road_limit',
      prefs: {'layout': 'classic', 'speedLimit': 80, 'roadLimits': false},
    );
  });

  testWidgets('service settings with papers', (t) async {
    final now = DateTime.now();
    await shoot(
      t,
      'settings_papers',
      prefs: {
        'odometerKm': 85420.0,
        'paper_insurance': now
            .add(const Duration(days: 12))
            .millisecondsSinceEpoch,
        'paper_licence': now
            .add(const Duration(days: 200))
            .millisecondsSinceEpoch,
      },
      screen: const SettingsScreen(section: SettingsSection.service),
    );
  });

  testWidgets('driving settings with places', (t) async {
    await shoot(
      t,
      'settings_places',
      prefs: {
        'homeAddress': 'Nugegoda',
        'workAddress': 'World Trade Center, Colombo',
      },
      screen: const SettingsScreen(section: SettingsSection.driving),
    );
  });
}
