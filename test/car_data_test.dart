// Fault codes, fuel economy and service reminders.
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/fault_codes.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('decodes fault codes', () {
    // CAN, two codes from one ECU.
    expect(decodeFaultCodes('43020420C0A0', can: true), ['P0420', 'U00A0']);
    // CAN multi-frame.
    expect(decodeFaultCodes('00A\n0:43040A800171\n1:0300013000', can: true), [
      'P0130',
      'P0171',
      'P0300',
      'P0A80',
    ]);
    // Older protocol: three codes per line, zero padding.
    expect(decodeFaultCodes('430420017100000', can: false), ['P0171', 'P0420']);
    expect(decodeFaultCodes('NODATA', can: true), isEmpty);
    expect(describeFaultCode('P0A80'), 'Replace hybrid battery pack');
    expect(describeFaultCode('B1234'), contains('Body'));
  });

  testWidgets('classic with car data chips', (t) async {
    await shoot(
      t,
      'classic_car_data',
      prefs: {
        'layout': 'classic',
        'carLinkSource': 'simulate',
        'odometerKm': 48210.0,
        'svc_oil_done': 43500.0,
      },
      before: () async {
        await CarLink.instance.restart();
        CarLink.instance.toggleSimulatedMil();
      },
    );
    await _stop();
  });

  testWidgets('service settings', (t) async {
    await shoot(
      t,
      'settings_service',
      prefs: {
        'odometerKm': 48210.0,
        'svc_oil_done': 43500.0,
        'svc_tyres_done': 40000.0,
        'svc_air_done': 40000.0,
        'svc_brakes_done': 40000.0,
      },
      screen: const SettingsScreen(section: SettingsSection.service),
    );
  });
}

Future<void> _stop() async {
  AppSettings.instance.carLinkSource = CarLinkSource.off;
  await CarLink.instance.restart();
}
