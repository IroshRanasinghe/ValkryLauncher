import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shown = [
  'Classic',
  'Halo',
  'Dashboard',
  'Minimal',
  'Cockpit',
  'Neon',
  'Skyline',
  'Side dock',
];

Future<void> _load(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  await AppSettings.load();
}

void main() {
  test('a saved hidden layout opens as Classic', () async {
    for (final l in HomeLayout.values) {
      await _load({'flutter.layout': l.name});
      expect(
        AppSettings.instance.layout,
        _shown.contains(l.label) ? l : HomeLayout.classic,
      );
    }
  });

  testWidgets('swipes only go through the shown layouts', (t) async {
    await _load({'flutter.layout': 'classic'});
    await t.pumpWidget(const SizedBox());
    final context = t.element(find.byType(SizedBox));
    final s = AppSettings.instance;

    Future<List<String>> round(Swipe swipe) async {
      final seen = <String>[];
      for (var i = 0; i < _shown.length; i++) {
        seen.add(s.layout.label);
        await runGesture(context, swipe);
      }
      expect(s.layout, HomeLayout.classic);
      return seen;
    }

    expect(await round(Swipe.left), _shown);
    expect(await round(Swipe.right), [
      'Classic',
      ..._shown.skip(1).toList().reversed,
    ]);
  });

  testWidgets('Settings offers only the shown layouts', (t) async {
    await _load({});
    // Tall enough for the whole list: it scrolls on a head unit.
    t.view.physicalSize = const Size(3088, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await t.pumpAndSettle();
    await t.tap(find.text('Appearance'));
    await t.pumpAndSettle();
    await t.tap(find.text('Layout'));
    await t.pumpAndSettle();
    for (final l in HomeLayout.values) {
      expect(
        find.text(l.label),
        _shown.contains(l.label) ? findsWidgets : findsNothing,
        reason: l.label,
      );
    }
  });
}
