// What Neon and Cockpit show beyond the other layouts: the next hours'
// weather, the sound wave as progress bar, and the limit beside the dial.
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/services/weather_service.dart';
import 'package:car_launcher/services/native_bridge.dart';
import 'package:car_launcher/widgets/home_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);
  final w = WeatherService.instance;

  // shoot() takes the screen away again; this puts it back to look at it.
  Future<void> reopen(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: HomeScreen(night: true)));
    await t.pump(const Duration(seconds: 1));
  }

  test('reads the hours of a forecast and skips broken ones', () {
    final hours = WeatherService.parseHours({
      'time': ['2026-12-17T11:00', '2026-12-17T12:00', 'x', '2026-12-17T14:00'],
      'temperature_2m': [28.4, 29, 30, null],
      'weather_code': [3, 61, 0, 0],
    });
    expect(hours.map((h) => (h.at.hour, h.temp, h.code)), [
      (11, 28.4, 3),
      (12, 29.0, 61),
    ]);
    expect(WeatherService.parseHours(null), isEmpty);
    expect(WeatherService.parseHours({'time': 'x'}), isEmpty);
  });

  test('hours that have passed are not shown', () {
    final now = DateTime.now();
    w.hours = [
      for (var i = -2; i < 8; i++)
        HourWeather(now.add(Duration(hours: i, minutes: 1)), 28, 3),
    ];
    expect(w.nextHours(4), hasLength(4));
    expect(w.nextHours(4).first.at.isAfter(now), isTrue);
    w.hours = [HourWeather(now.subtract(const Duration(hours: 1)), 28, 3)];
    expect(w.nextHours(4), isEmpty);
  });

  for (final (name, size) in const [
    ('wide', null),
    ('800', Size(800, 480)),
    ('1024', Size(1024, 600)),
  ]) {
    for (final l in ['cockpit', 'neon']) {
      testWidgets('$l with a speed limit, $name', (t) async {
        await shoot(
          t,
          '${l}_limit_$name',
          size: size,
          prefs: {
            'layout': l,
            'speedLimit': 70,
            'carPhoto': 'grey',
            'carModelName': 'Aqua',
            'userName': 'Nimal',
          },
        );
        expect(t.takeException(), isNull);
        await reopen(t);
        expect(find.byType(LimitSign), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('without a forecast Cockpit shows the weather now', (t) async {
    await shoot(
      t,
      'cockpit_no_hours',
      prefs: {'layout': 'cockpit'},
      before: () async => w.hours = const [],
    );
    expect(t.takeException(), isNull);
    await reopen(t);
    expect(find.text('Cloudy'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the wave is told how much of the song has played', (t) async {
    double? part;
    Future<void> show(NowPlaying np) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 80,
            child: MediaProgress(
              np: np,
              bar: (p) {
                part = p;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await show(
      const NowPlaying(
        access: true,
        active: true,
        position: Duration(minutes: 1),
        duration: Duration(minutes: 4),
      ),
    );
    expect(part, 0.25);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('4:00'), findsOneWidget);
    // A radio stream has no end.
    await show(const NowPlaying(access: true, active: true));
    expect(part, 1);
    expect(find.text('LIVE'), findsOneWidget);
  });
}
