import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('tiles open a page; a row opens its choices', (t) async {
    SharedPreferences.setMockInitialValues({'flutter.carPhoto': 'grey'});
    await AppSettings.load();
    t.view.physicalSize = const Size(3088, 1440);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await t.pumpAndSettle();

    // The tile page: one tile per section.
    for (final s in SettingsSection.values) {
      expect(find.text(s.label), findsOneWidget);
    }
    await t.tap(find.text('Appearance'));
    await t.pumpAndSettle();

    // Scroll down to Accent colour, open it and pick Blue.
    final page = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await t.scrollUntilVisible(
      find.text('Accent colour'),
      200,
      scrollable: page,
    );
    await t.pumpAndSettle();
    final before = t.state<ScrollableState>(page).position.pixels;
    await t.tap(find.text('Accent colour'));
    await t.pumpAndSettle();
    await t.tap(find.text('Blue').last);
    await t.pumpAndSettle();
    expect(AppSettings.instance.accentChoice.name, 'blue');
    expect(find.byType(Dialog), findsNothing);
    expect(t.state<ScrollableState>(page).position.pixels, before);

    // Back goes to the tiles, not out of settings.
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Reverse camera'), findsOneWidget);
  });

  for (final section in ['Driving', 'Car']) {
    testWidgets('settings $section page', (t) async {
      await shoot(
        t,
        'settings_${section.toLowerCase()}',
        prefs: {'carPhoto': 'grey'},
        screen: const SettingsScreen(),
        settingsSection: section,
      );
    });
  }

  testWidgets('settings tiles', (t) async {
    await shoot(
      t,
      'settings_tiles',
      prefs: {'carPhoto': 'grey'},
      screen: const SettingsScreen(),
    );
  });
}
