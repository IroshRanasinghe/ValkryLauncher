// The Service screen: its sums, and the screen itself.
import 'dart:convert';

import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/service_stats.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/trip_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

Trip _trip(DateTime d, double km) => Trip(start: d, end: d, km: km);

String _trips(int days) {
  final now = DateTime.now();
  return jsonEncode([
    for (var i = 0; i < days; i++)
      _trip(
        DateTime(now.year, now.month, now.day - i),
        25.0 + (i * 7) % 29,
      ).toJson(),
  ]);
}

String _costs() {
  final y = DateTime.now().year;
  return jsonEncode([
    for (final (m, k, a) in const [
      (1, ExpenseKind.service, 14500.0),
      (2, ExpenseKind.repair, 6500.0),
      (5, ExpenseKind.tyres, 42000.0),
      (5, ExpenseKind.parking, 900.0),
    ])
      Expense(date: DateTime(y, m, 1), kind: k, amount: a).toJson(),
  ]);
}

Map<String, Object> _prefs() => {
  'odometerKm': 84320.0,
  'svc_oil_done': 79650.0,
  'svc_tyres_done': 73000.0,
  'svc_air_done': 71900.0,
  'svc_brakes_done': 79650.0,
  'trips': _trips(56),
  'expenses': _costs(),
  'paper_insurance': DateTime.now()
      .add(const Duration(days: 19))
      .millisecondsSinceEpoch,
  'paper_licence': DateTime.now()
      .add(const Duration(days: 185))
      .millisecondsSinceEpoch,
};

void main() {
  setUpAll(loadFonts);

  group('sums', () {
    final now = DateTime(2026, 12, 17, 15);

    test('pace needs a week of drives', () {
      expect(kmPerDay([], now), isNull);
      expect(kmPerDay([_trip(DateTime(2026, 12, 12), 60)], now), isNull);
      expect(kmPerDay([_trip(DateTime(2026, 12, 11, 23), 70)], now), 10);
    });

    test('pace counts the last 30 days only', () {
      final trips = [
        _trip(DateTime(2026, 12, 17, 8), 300),
        _trip(DateTime(2026, 11, 17, 8), 999), // 30 days ago: outside
      ];
      expect(kmPerDay(trips, now), 10);
    });

    test('due date', () {
      expect(dueDate(330, 38, now), DateTime(2026, 12, 26));
      expect(dueDate(330, null, now), isNull);
      expect(dueDate(-5, 38, now), isNull);
      expect(dueDate(20000, 0.5, now), isNull);
    });

    test('weeks end today', () {
      final trips = [
        _trip(DateTime(2026, 12, 17, 8), 5),
        _trip(DateTime(2026, 12, 11, 8), 7), // first day of this week
        _trip(DateTime(2026, 12, 10, 8), 12), // week before
        _trip(DateTime(2026, 10, 22, 8), 100), // just too old
      ];
      final w = weeklyKm(trips, now);
      expect(w.length, 8);
      expect(w.last.start, DateTime(2026, 12, 11));
      expect(w.first.start, DateTime(2026, 10, 23));
      expect([w[7].km, w[6].km, w[0].km], [12, 12, 0]);
    });

    test('average leaves out weeks before the first drive', () {
      final trips = [
        _trip(DateTime(2026, 12, 17), 100),
        _trip(DateTime(2026, 12, 8), 200),
      ];
      expect(averageWeekKm(trips, now), 150);
      expect(averageWeekKm([], now), 0);
    });

    test('costs per month: this year, car work only', () {
      Expense e(DateTime d, ExpenseKind k) =>
          Expense(date: d, kind: k, amount: 100);
      final m = monthlyServiceCosts([
        e(DateTime(2026, 2), ExpenseKind.service),
        e(DateTime(2026, 2, 9), ExpenseKind.repair),
        e(DateTime(2026, 9), ExpenseKind.tyres),
        e(DateTime(2026, 9), ExpenseKind.parking),
        e(DateTime(2025, 2), ExpenseKind.service),
      ], 2026);
      expect(m[1], 200);
      expect(m[8], 100);
      expect(m.reduce((a, b) => a + b), 300);
    });
  });

  const screen = SettingsScreen(section: SettingsSection.service);
  Future<void> load() async => TripLog.instance.load();

  testWidgets('shows what is left, and Done today resets it', (t) async {
    await shoot(
      t,
      'service_graphs',
      prefs: _prefs(),
      screen: screen,
      before: load,
      check: () async {
        expect(
          find.textContaining(RegExp('^330 km'), findRichText: true),
          findsOne,
        );
        expect(find.textContaining('Due soon', findRichText: true), findsOne);
        expect(find.textContaining('Overdue', findRichText: true), findsOne);
        // The overdue item is picked first.
        expect(find.text('Tyre rotation every'), findsOne);

        await t.tap(find.text('Engine oil'));
        await t.pump();
        await t.tap(find.text('7,500 km'));
        await t.pump();
        final s = AppSettings.instance;
        expect(s.serviceInterval(serviceItems.first), 7500);
        await t.tap(find.text('Done today'));
        await t.pump();
        expect(s.serviceLeftKm(serviceItems.first), 7500);
      },
    );
  });

  testWidgets('tapping a column shows its number', (t) async {
    await shoot(
      t,
      'service_graphs_day',
      prefs: _prefs(),
      night: false,
      screen: screen,
      before: load,
      check: () async {
        expect(find.textContaining('63,000', findRichText: true), findsOne);
        final may = find.bySemanticsLabel(RegExp('^May: '));
        await t.ensureVisible(may);
        await t.pump();
        await t.tap(may);
        await t.pump();
        expect(find.textContaining('42,000', findRichText: true), findsOne);
      },
    );
  });

  testWidgets('papers open their dates', (t) async {
    await shoot(
      t,
      'service_papers',
      prefs: _prefs(),
      screen: screen,
      before: load,
      check: () async {
        await t.ensureVisible(find.text('Insurance'));
        await t.pump();
        await t.tap(find.text('Insurance'));
        await t.pumpAndSettle();
        expect(find.text('Remind me'), findsOne);
        expect(find.text('Renewed'), findsNWidgets(2));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/service_papers_open.png'),
        );
      },
    );
  });

  testWidgets('nothing entered yet', (t) async {
    await shoot(
      t,
      'service_empty',
      prefs: {},
      screen: screen,
      before: load,
      check: () {
        expect(find.text('Enter odometer'), findsOne);
        expect(find.textContaining('as you drive'), findsOne);
      },
    );
  });

  for (final (name, size) in const [
    ('1024', Size(1024, 600)),
    ('portrait', Size(768, 1024)),
  ]) {
    testWidgets('fits $name', (t) async {
      await shoot(
        t,
        'service_$name',
        prefs: _prefs(),
        screen: screen,
        before: load,
        size: size,
      );
      expect(t.takeException(), isNull);
    });
  }
}
