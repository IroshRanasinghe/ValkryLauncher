import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/snowfall.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Christmas season runs 1 December to 6 January', () {
    expect(isChristmasSeason(DateTime(2026, 11, 30)), isFalse);
    expect(isChristmasSeason(DateTime(2026, 12, 1)), isTrue);
    expect(isChristmasSeason(DateTime(2026, 12, 25)), isTrue);
    expect(isChristmasSeason(DateTime(2027, 1, 6)), isTrue);
    expect(isChristmasSeason(DateTime(2027, 1, 7)), isFalse);
  });

  test('auto by default; on swaps the accent to festive red', () async {
    SharedPreferences.setMockInitialValues({'flutter.accent': 'blue'});
    await AppSettings.load();
    final s = AppSettings.instance;
    expect(s.festiveTheme, FestiveTheme.auto);
    expect(s.christmasOn, isChristmasSeason(DateTime.now()));

    s.festiveTheme = FestiveTheme.christmas;
    expect(s.christmasOn, isTrue);
    expect(s.accentColor, christmasRed);
    expect(s.christmasSnow, isTrue);

    s.festiveTheme = FestiveTheme.off;
    expect(s.accentColor, AccentChoice.blue.color);
  });

  testWidgets('snow paints and lets touches through', (t) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(onTap: () => taps++),
            ),
            const Positioned.fill(child: Snowfall()),
          ],
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    await t.tapAt(const Offset(200, 200));
    expect(taps, 1);
  });
}
