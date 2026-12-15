// Drive score, fuel range, costs, driving notices and phone link.
import 'dart:convert';
import 'dart:typed_data';

import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/trips_screen.dart';
import 'package:car_launcher/services/drive_notices.dart';
import 'package:car_launcher/services/fuel_range.dart';
import 'package:car_launcher/services/native_bridge.dart';
import 'package:car_launcher/services/phone_link.dart';
import 'package:car_launcher/services/trip_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

Map<String, Object> _app(String label, String pkg) => {
  'label': label,
  'package': pkg,
  'icon': Uint8List(0),
  'system': false,
  'category': -1,
};

void main() {
  setUpAll(loadFonts);

  test('drive score and tip', () {
    final d = DateTime(2026);
    final smooth = Trip(start: d, end: d, km: 20, seconds: 1800);
    expect(driveScore(smooth), 100);
    expect(driveTip(smooth), contains('Smooth'));
    final rough = Trip(
      start: d,
      end: d,
      km: 20,
      seconds: 1800,
      brakes: 4,
      accels: 1,
      speedingSec: 180,
    );
    expect(driveScore(rough), 100 - 16 - 3 - 15);
    expect(driveTip(rough), startsWith('4 harsh brakes'));
    final fast = Trip(
      start: d,
      end: d,
      km: 20,
      seconds: 1200,
      speedingSec: 600,
    );
    expect(driveScore(fast), 70); // capped at 30 points
    expect(driveTip(fast), contains('Over the limit for 10 min'));
  });

  test('litres left from fill-ups', () {
    final d = DateTime(2026);
    final fills = [
      Refuel(date: d, liters: 30, cost: 1, odometer: 1000),
      Refuel(
        date: d.add(const Duration(days: 3)),
        liters: 5,
        cost: 1,
        odometer: 1200,
        full: false,
      ),
    ];
    // 36 L tank + 5 L top-up − 400 km at 20 km/L.
    expect(
      litersLeftFromFills(fills: fills, odometer: 1400, tank: 36, kmL: 20),
      21,
    );
    expect(
      litersLeftFromFills(fills: fills, odometer: 3000, tank: 36, kmL: 20),
      0,
    );
    expect(
      litersLeftFromFills(fills: const [], odometer: 1400, tank: 36, kmL: 20),
      isNull,
    );
  });

  test('phone link apps', () {
    AppInfo a(String l, String p) =>
        AppInfo(label: l, package: p, icon: Uint8List(0));
    expect(isProjectionApp(a('ZLink', 'com.zjinnova.zlink')), isTrue);
    expect(isProjectionApp(a('CarPlay', 'com.example.box')), isTrue);
    expect(isProjectionApp(a('Android Auto', 'com.unit.aa')), isTrue);
    expect(isProjectionApp(a('Maps', 'com.google.android.apps.maps')), isFalse);
  });

  String trips() {
    final now = DateTime.now();
    return jsonEncode([
      for (var i = 0; i < 5; i++)
        (Trip(
                start: now.subtract(Duration(days: i, hours: 3)),
                end: now.subtract(Duration(days: i, hours: 2, minutes: 30)),
                km: 9.5 + i * 4,
                seconds: (24 + i * 5) * 60,
                maxKmh: 60 + i * 8,
                brakes: i,
                accels: i ~/ 2,
                speedingSec: i * 40,
              )
              ..score = driveScore(
                Trip(
                  start: now,
                  end: now,
                  km: 1,
                  seconds: (24 + i * 5) * 60,
                  brakes: i,
                  accels: i ~/ 2,
                  speedingSec: i * 40,
                ),
              ))
            .toJson(),
    ]);
  }

  String fills() {
    final now = DateTime.now();
    return jsonEncode([
      Refuel(
        date: now.subtract(const Duration(days: 30)),
        liters: 30,
        cost: 9150,
        odometer: 84200,
      ).toJson(),
      Refuel(
        date: now.subtract(const Duration(days: 9)),
        liters: 27,
        cost: 8240,
        odometer: 84790,
      ).toJson(),
    ]);
  }

  String costs() {
    final now = DateTime.now();
    return jsonEncode([
      Expense(
        date: now.subtract(const Duration(days: 2)),
        kind: ExpenseKind.service,
        amount: 18500,
        note: '85,000 km service',
      ).toJson(),
      Expense(
        date: now.subtract(const Duration(days: 6)),
        kind: ExpenseKind.toll,
        amount: 600,
        note: 'Southern Expressway',
      ).toJson(),
      Expense(
        date: now.subtract(const Duration(days: 12)),
        kind: ExpenseKind.parking,
        amount: 200,
      ).toJson(),
      Expense(
        date: now.subtract(const Duration(days: 20)),
        kind: ExpenseKind.wash,
        amount: 1500,
      ).toJson(),
    ]);
  }

  testWidgets('trips with scores', (t) async {
    await shoot(
      t,
      'trips_scores',
      prefs: {'trips': trips()},
      screen: const TripsScreen(),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('costs', (t) async {
    await shoot(
      t,
      'trips_costs',
      prefs: {'refuels': fills(), 'expenses': costs()},
      screen: const TripsScreen(tab: TripsTab.costs),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('fuel with range', (t) async {
    await shoot(
      t,
      'trips_fuel_range',
      prefs: {'refuels': fills(), 'odometerKm': 85100.0},
      screen: const TripsScreen(tab: TripsTab.fuel),
      before: () async => TripLog.instance.load(),
    );
  });

  testWidgets('drive score notice and low fuel chip', (t) async {
    await shoot(
      t,
      'home_notice',
      prefs: {'layout': 'classic', 'refuels': fills(), 'odometerKm': 85560.0},
      before: () async {
        TripLog.instance.load();
        final d = DateTime.now();
        final trip = Trip(
          start: d,
          end: d,
          km: 14.2,
          seconds: 1500,
          brakes: 3,
          accels: 1,
        )..score = 85;
        DriveNotices.instance.show(
          Notice(
            id: 'score',
            icon: Icons.emoji_events_rounded,
            title: 'Drive score 85  ·  14.2 km',
            text: driveTip(trip),
            color: scoreColor(85),
          ),
        );
        expect(FuelRange.low, isTrue);
      },
    );
    DriveNotices.instance.dismiss();
  });

  testWidgets('driving settings reminders', (t) async {
    await shoot(
      t,
      'settings_reminders',
      prefs: {},
      screen: const SettingsScreen(section: SettingsSection.driving),
      before: () async {},
    );
  });

  testWidgets('phone link settings', (t) async {
    await shoot(
      t,
      'settings_phone_link',
      prefs: {},
      apps: [
        _app('ZLink', 'com.zjinnova.zlink'),
        _app('Maps', 'com.google.android.apps.maps'),
        _app('AutoKit', 'cn.manstep.phonemirrorBox'),
      ],
      screen: const SettingsScreen(section: SettingsSection.phoneLink),
    );
  });

  testWidgets('home still fine', (t) async {
    await shoot(
      t,
      'home_after_extras',
      prefs: {'layout': 'halo'},
      screen: const HomeScreen(night: true),
    );
  });
}
