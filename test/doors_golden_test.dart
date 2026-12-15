// Door alert and the Doors & car data settings page, using the simulation.
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('door reply parsing', () {
    final bytes = CarLink.replyBytes('0:61A7000020\n1:00000000')!;
    expect(bytes, [0x61, 0xA7, 0x00, 0x00, 0x20, 0, 0, 0, 0]);
    expect(CarLink.replyBytes('NO DATA'), isNull);
    final map = CarLink.parseDoorMap('FL=4.5 rr=!3.0 XX=1.1');
    expect(map.keys, [Door.fl, Door.rr]);
    expect(map[Door.rr]!.inverted, isTrue);
  });

  testWidgets('classic with a door open', (t) async {
    await shoot(
      t,
      'classic_door_open',
      prefs: {'layout': 'classic', 'carLinkSource': 'simulate'},
      before: () async {
        await CarLink.instance.restart();
        CarLink.instance.toggleSimulated(Door.rl);
      },
    );
    await _stopSim();
  });

  testWidgets('doors settings page', (t) async {
    await shoot(
      t,
      'settings_doors',
      prefs: {'layout': 'classic', 'carLinkSource': 'simulate'},
      before: () async {
        await CarLink.instance.restart();
        CarLink.instance
          ..toggleSimulated(Door.fl)
          ..toggleSimulated(Door.boot);
      },
      screen: const SettingsScreen(),
      settingsSection: 'Doors & car data',
    );
    await _stopSim();
  });
}

/// Stops the simulation (and its beep timer) before the test ends.
Future<void> _stopSim() async {
  AppSettings.instance.carLinkSource = CarLinkSource.off;
  await CarLink.instance.restart();
}
