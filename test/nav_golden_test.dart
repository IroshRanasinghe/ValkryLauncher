// Layouts while navigating (next-turn card). Kept in its own file because
// the platform streams are shared for the whole test run.
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('classic navigating, blue accent, line icons', (t) async {
    await shoot(
      t,
      'classic_nav_blue',
      navigating: true,
      prefs: {'layout': 'classic', 'accent': 'blue', 'dockStyle': 'lineIcons'},
    );
  });

  testWidgets('calm navigating, day', (t) async {
    await shoot(
      t,
      'calm_nav_day',
      night: false,
      navigating: true,
      prefs: {'layout': 'calm', 'speedLimit': 60},
    );
  });
}
