import 'dart:typed_data';

import 'package:car_launcher/screens/car_link_page.dart';
import 'package:car_launcher/screens/headlights_setup.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/drive_notices.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/headlights.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/tpms.dart';
import 'package:car_launcher/services/tpms_codec.dart';
import 'package:car_launcher/services/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

Future<void> load([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues({
    for (final e in prefs.entries) 'flutter.${e.key}': e.value,
  });
  await AppSettings.load();
}

List<int> hex(String s) => [
  for (final b in s.split(' ')) int.parse(b, radix: 16),
];

final now = DateTime(2026, 12, 17, 10);

/// A "TPMS1_" advert.
List<int> capData(
  int pascal, {
  double c = 25,
  int battery = 90,
  int alarm = 0,
}) {
  final b = ByteData(16)
    ..setUint8(0, 0x80)
    ..setInt32(6, pascal, Endian.little)
    ..setInt32(10, (c * 100).round(), Endian.little)
    ..setUint8(14, battery)
    ..setUint8(15, alarm);
  return b.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  final tpms = Tpms.instance;
  final calls = <MethodCall>[];
  late Object? Function(MethodCall) sense;

  setUp(() async {
    await load();
    calls.clear();
    sense = (_) => true;
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['car_launcher/sense', 'car_launcher/system']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (c) async {
        calls.add(c);
        return ch.endsWith('sense') ? sense(c) : true;
      });
    }
  });

  tearDown(() {
    tpms.reset();
    Headlights.instance.reset();
    DriveNotices.instance
      ..dismiss()
      ..reset();
  });

  group('sensor data', () {
    test('USB frames, also in pieces and after rubbish', () {
      final d = UsbTyreDecoder();
      expect(d.add(hex('00 55 AA 08 10 24'), now), isEmpty);
      final e = d.add(hex('49 00 8A 55 AA 08 01 47 47 00 F6'), now);
      expect(e, hasLength(2));
      final rl = e[0] as UsbTyreData, fr = e[1] as UsbTyreData;
      expect(rl.position, 0x10);
      expect(rl.reading!.kpa, closeTo(123.84, 0.01));
      expect(rl.reading!.tempC, 23);
      expect(fr.position, 0x01);
      expect(fr.reading!.kpa, closeTo(244.2, 0.1));
    });

    test('USB frame with a wrong checksum is dropped', () {
      final d = UsbTyreDecoder();
      expect(d.add(hex('55 AA 08 10 24 49 00 8B'), now), isEmpty);
      expect(d.add(hex('55 AA 08 10 24 49 00 8A'), now), hasLength(1));
    });

    test('USB status bits', () {
      UsbTyreData one(int status) =>
          UsbTyreDecoder()
                  .add(UsbTyreDecoder.frame([0x00, 0x40, 0x49, status]), now)
                  .single
              as UsbTyreData;
      expect(one(0x08).reading!.alarm, true);
      expect(one(0x10).reading!.batteryLow, true);
      expect(one(0x20).reading, null);
      expect(one(0).reading!.alarm, false);
    });

    test('learning commands', () {
      expect(UsbTyreDecoder.learn(0x10), hex('55 AA 06 01 10 E8'));
      expect(UsbTyreDecoder.stopLearning(), hex('55 AA 06 06 00 FF'));
    });

    test('Bluetooth "BR" sensor, from a recorded advert', () {
      // 08 ff 28 1d 13 01 05 a3 76: 2.9 V, 19 °C, 26.1 psi with the air's own.
      final r = readBleTyre(
        company: 0x1D28,
        data: hex('13 01 05 A3 76'),
        services: ['27a5'],
        at: now,
      )!;
      expect(r.tempC, 19);
      expect(r.kpa / 6.894757, closeTo(11.4, 0.1));
      expect(r.batteryLow, false);
      expect(r.alarm, true);
    });

    test('Bluetooth "TPMS1" sensor', () {
      final r = readBleTyre(
        company: 0x100,
        data: capData(230000, c: -4.5, battery: 10),
        services: ['fbb0'],
        at: now,
      )!;
      expect(r.kpa, 230);
      expect(r.tempC, -4.5);
      expect(r.batteryLow, true);
    });

    test('other Bluetooth gadgets are not tyres', () {
      TyreReading? r(int company, List<int> data, List<String> services) =>
          readBleTyre(
            company: company,
            data: data,
            services: services,
            at: now,
          );
      expect(r(0x4C, capData(230000), []), null);
      expect(r(0x100, capData(230000), ['180f']), null);
      expect(r(0x100, capData(-5), ['fbb0']), null);
      expect(r(0x100, capData(230000).sublist(2), ['fbb0']), null);
      expect(r(0x100, capData(900000000), ['fbb0']), null);
    });
  });

  test('units', () {
    expect(PressureUnit.psi.format(220.6), '32 psi');
    expect(PressureUnit.bar.format(220.6), '2.2 bar');
    expect(PressureUnit.kpa.format(220.6), '221 kPa');
  });

  group('tyres', () {
    var time = now;

    Future<void> bt(Map<String, Object> prefs) async {
      await load({'tpmsSource': 'bluetooth', ...prefs});
      await tpms.restart();
      time = now;
      tpms.clock = () => time;
    }

    void hear(String id, double kpa, {double c = 25, int alarm = 0}) =>
        tpms.onEvent({
          'address': id,
          'name': 'TPMS1_$id',
          'services': ['fbb0'],
          'company': 0x100,
          'data': capData((kpa * 1000).round(), c: c, alarm: alarm),
        });

    testWidgets('starts listening, or says why not', (t) async {
      await bt({});
      expect(
        calls.lastWhere((c) => c.method == 'tyreStart').arguments['source'],
        'bluetooth',
      );
      sense = (c) => c.method != 'tyrePermission';
      calls.clear();
      await tpms.restart();
      expect(tpms.state, LinkState.error);
      expect(calls.map((c) => c.method), isNot(contains('tyreStart')));
    });

    testWidgets('sensors are put on wheels and swapped', (t) async {
      await bt({});
      hear('A', 230);
      hear('B', 225);
      expect(tpms.unassigned, hasLength(2));
      expect(tpms.hasReadings, false);
      tpms
        ..assign('A', Wheel.fl)
        ..assign('B', Wheel.rr);
      expect(tpms.reading(Wheel.fl)!.kpa, 230);
      tpms.assign('A', Wheel.rr);
      expect(tpms.reading(Wheel.rr)!.kpa, 230);
      expect(tpms.reading(Wheel.fl)!.kpa, 225);
      // A new sensor replaces the one that was there.
      hear('C', 210);
      tpms.assign('C', Wheel.fl);
      expect(tpms.unassigned, ['B']);
      expect(AppSettings.instance.tpmsSensors, {'A': 'rr', 'C': 'fl'});
    });

    testWidgets('low: warns once, and clears a little above the limit', (
      t,
    ) async {
      await bt({'tpmsSensors': '{"A":"fl"}'});
      hear('A', 181);
      expect(DriveNotices.instance.current, null);
      hear('A', 179);
      expect(tpms.alertsFor(Wheel.fl), {TyreAlert.low});
      expect(DriveNotices.instance.current!.title, 'Front left low · 26 psi');
      DriveNotices.instance.dismiss();
      hear('A', 182);
      expect(tpms.alertsFor(Wheel.fl), {TyreAlert.low});
      expect(DriveNotices.instance.current, null);
      hear('A', 190);
      expect(tpms.troubled, isEmpty);
    });

    testWidgets('losing air: fast drop, the sensor\'s alarm, not cooling', (
      t,
    ) async {
      await bt({'tpmsSensors': '{"A":"fl"}'});
      hear('A', 240);
      time = now.add(const Duration(minutes: 5));
      hear('A', 219);
      expect(tpms.alertsFor(Wheel.fl), {TyreAlert.losing});
      expect(DriveNotices.instance.current!.title, contains('losing air'));
      DriveNotices.instance.dismiss();
      // Steady since: over.
      time = now.add(const Duration(minutes: 17));
      hear('A', 219);
      expect(tpms.troubled, isEmpty);
      // The same drop over half an hour is a tyre cooling down.
      time = now.add(const Duration(minutes: 50));
      hear('A', 198);
      expect(tpms.troubled, isEmpty);
      hear('A', 198, alarm: 1);
      expect(tpms.alertsFor(Wheel.fl), {TyreAlert.losing});
      DriveNotices.instance.dismiss();
    });

    testWidgets('hot, switched-off warnings, other cars', (t) async {
      await bt({'tpmsSensors': '{"A":"fl"}', 'tpmsAlerts': false});
      hear('A', 230, c: 95);
      expect(tpms.alertsFor(Wheel.fl), {TyreAlert.hot});
      expect(DriveNotices.instance.current, null);
      for (var i = 0; i < 60; i++) {
        time = now.add(Duration(seconds: i));
        hear('X$i', 50);
      }
      expect(tpms.sensors.length, 40);
      expect(tpms.sensors, contains('A'));
      expect(tpms.sensors, contains('X59'));
      expect(tpms.troubled, [Wheel.fl]);
    });

    testWidgets('last readings come back, without raising alerts', (t) async {
      await load({
        'tpmsSource': 'bluetooth',
        'tpmsSensors': '{"A":"fl"}',
        'tpmsLast':
            '{"A":{"kpa":120,"c":20,"b":false,'
            '"at":${DateTime.now().millisecondsSinceEpoch}}}',
      });
      tpms.start();
      await t.pump();
      expect(tpms.reading(Wheel.fl)!.kpa, 120);
      expect(tpms.troubled, isEmpty);
      tpms.reset();
    });

    testWidgets('USB receiver: wheels, lost signal, learning', (t) async {
      await load({'tpmsSource': 'usb', 'tpmsUsb': '1a86:7523'});
      await tpms.restart();
      expect(
        calls.lastWhere((c) => c.method == 'tyreStart').arguments['device'],
        '1a86:7523',
      );
      expect(
        calls.singleWhere((c) => c.method == 'usbRemember').arguments['on'],
        true,
      );
      void usb(List<int> body) =>
          tpms.onEvent({'usb': Uint8List.fromList(UsbTyreDecoder.frame(body))});
      usb([0x11, 0x47, 0x47, 0]);
      expect(tpms.reading(Wheel.rr)!.kpa, closeTo(244.2, 0.1));
      final at = tpms.reading(Wheel.rr)!.at;
      usb([0x11, 0x47, 0x47, 0x20]);
      expect(tpms.reading(Wheel.rr)!.at, at);
      tpms.assign('usb:11', Wheel.fl);
      expect(tpms.reading(Wheel.fl)!.kpa, closeTo(244.2, 0.1));
      expect(tpms.sensorOf(Wheel.rr), 'usb:00');
      await tpms.learn(Wheel.fl);
      expect(
        calls.lastWhere((c) => c.method == 'tyreSend').arguments['bytes'],
        UsbTyreDecoder.learn(0x11),
      );
      expect(tpms.learning, Wheel.fl);
      usb([0x18, 0x11]);
      expect(tpms.learning, null);
    });

    testWidgets('Bluetooth data is ignored while on USB', (t) async {
      await load({'tpmsSource': 'usb', 'tpmsUsb': 'x'});
      await tpms.restart();
      hear('A', 230);
      expect(tpms.sensors, isEmpty);
    });
  });

  group('OBD adapter', () {
    Future<Map<dynamic, dynamic>> connect(Map<String, Object> prefs) async {
      await load({'carLinkSource': 'obd', ...prefs});
      await CarLink.instance.restart();
      return calls.singleWhere((c) => c.method == 'carLinkConnect').arguments
          as Map;
    }

    testWidgets('USB: no Bluetooth question, usb address', (t) async {
      final a = await connect({'obdAdapter': 'usb', 'obdUsb': '0403:6001'});
      expect(a['address'], 'usb:0403:6001');
      expect(calls.map((c) => c.method), isNot(contains('btPermission')));
      expect(calls.map((c) => c.method), contains('usbRemember'));
    });

    testWidgets('USB without a device asks for one', (t) async {
      await load({'carLinkSource': 'obd', 'obdAdapter': 'usb'});
      await CarLink.instance.restart();
      expect(CarLink.instance.state, LinkState.needsDevice);
    });

    testWidgets('a Wi-Fi adapter chosen earlier still is one', (t) async {
      final a = await connect({'obdWifi': true});
      expect(a['address'], 'tcp:192.168.0.10:35000');
      AppSettings.instance.obdAdapter = ObdAdapter.bluetooth;
      expect(AppSettings.instance.obdAdapter, ObdAdapter.bluetooth);
    });
  });

  group('headlights', () {
    test('finds the value that followed the lights', () {
      Map<String, String> r(String ill, String clock, String theme) => {
        'system:ill_state': ill,
        'prop:sys.clock': clock,
        'global:zz_theme': theme,
        'secure:same': 'x',
        'system:screen_brightness': ill == '1' ? '40' : '200',
      };
      final s = findLightSignal([
        r('0', '1', 'a'),
        r('1', '2', 'b'),
        r('0', '3', 'a'),
        r('1', '4', 'b'),
      ])!;
      expect(s, (key: 'system:ill_state', on: '1', off: '0'));
    });

    test('brightness alone, or a value that drifts, is not a signal', () {
      Map<String, String> r(String b, String n) => {
        'system:screen_brightness': b,
        'system:light_count': n,
      };
      expect(
        findLightSignal([
          r('200', '1'),
          r('40', '2'),
          r('200', '3'),
          r('40', '4'),
        ]),
        null,
      );
    });

    test('LT in the door map', () {
      expect(CarLink.parseLightBit('FL=3.5 LT=4.0'), (
        byte: 4,
        bit: 0,
        inverted: false,
      ));
      expect(CarLink.parseLightBit('lt=!2.7')!.inverted, true);
      expect(CarLink.parseLightBit('FL=3.5'), null);
      expect(CarLink.parseDoorMap('FL=3.5 LT=4.0').keys, [Door.fl]);
    });

    testWidgets('reads the learnt value', (t) async {
      await load({
        'lightSignal': ['system:ill', '1', '0'],
      });
      Object? value = '1';
      sense = (_) => value;
      await Headlights.instance.read();
      expect(Headlights.instance.on, true);
      value = '0';
      await Headlights.instance.read();
      expect(Headlights.instance.on, false);
      value = null;
      await Headlights.instance.read();
      expect(Headlights.instance.on, null);
    });

    testWidgets('setup: four steps, then it knows', (t) async {
      await load();
      var n = 0;
      sense = (c) => c.method == 'signals'
          ? {'night:mode': '${n++ % 2}', 'secure:x': 'y'}
          : null;
      await t.pumpWidget(const MaterialApp(home: HeadlightsSetup()));
      for (final b in ['off', 'on', 'off', 'on']) {
        await t.tap(find.text('They\'re $b'));
        await t.pump();
        await t.pump(const Duration(seconds: 3));
      }
      expect(find.text('Found it'), findsOneWidget);
      expect(AppSettings.instance.lightSignal, (
        key: 'night:mode',
        on: '1',
        off: '0',
      ));
    });

    testWidgets('dusk reminder knows the lights', (t) async {
      await load({
        'carLinkSource': 'simulate',
        'lightSignal': ['system:ill', '1', '0'],
      });
      Object? value = '1';
      sense = (_) => value;
      final w = WeatherService.instance;
      final clock = DateTime.now();
      w
        ..sunrise = clock.add(const Duration(hours: 1))
        ..sunset = clock.subtract(const Duration(minutes: 1));
      final notices = DriveNotices.instance..start();
      final d = DriveTracker.instance..speedKmh = 40;
      await Headlights.instance.read();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      d.notifyListeners();
      expect(notices.current, null);
      value = '0';
      await Headlights.instance.read();
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      d.notifyListeners();
      expect(notices.current?.title, 'Headlights are off');
      w.sunrise = w.sunset = null;
      notices.dismiss();
      d.speedKmh = 0;
    });
  });

  testWidgets('screens', (t) async {
    Future<void> simulate({bool flat = false}) async {
      await tpms.restart();
      if (flat) {
        tpms.togglePuncture();
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(seconds: 2));
        }
      }
    }

    await shoot(
      t,
      'tyres_page',
      prefs: {'tpmsSource': 'simulate'},
      screen: const SettingsScreen(section: SettingsSection.tyres),
      before: () => simulate(flat: true),
    );
    tpms.reset();
    for (final layout in ['mapFirst', 'classic']) {
      await shoot(
        t,
        'home_tyres_$layout',
        prefs: {
          'tpmsSource': 'simulate',
          'carLinkSource': 'simulate',
          'layout': layout,
        },
        before: () async {
          await CarLink.instance.restart();
          CarLink.instance.toggleSimulatedLights();
          await simulate(flat: layout == 'classic');
          DriveNotices.instance.dismiss();
        },
      );
      tpms.reset();
    }
    await shoot(
      t,
      'tyres_bluetooth',
      prefs: {'tpmsSource': 'bluetooth', 'tpmsSensors': '{"A":"fl"}'},
      night: false,
      screen: const SettingsScreen(section: SettingsSection.tyres),
      before: () async {
        await tpms.restart();
        for (final (id, kpa) in [('A', 225), ('80:EA:CA:10:20:30', 231)]) {
          tpms.onEvent({
            'address': id,
            'services': ['fbb0'],
            'company': 0x100,
            'data': capData(kpa * 1000),
          });
        }
        tpms.onEvent({'state': 'connected'});
      },
    );
    tpms.reset();
    await shoot(
      t,
      'obd_usb',
      prefs: {'carLinkSource': 'obd', 'obdAdapter': 'usb'},
      screen: const Scaffold(body: SingleChildScrollView(child: CarLinkPage())),
    );
    await shoot(t, 'settings_tiles', prefs: {}, screen: const SettingsScreen());
    DriveNotices.instance.dismiss();
    AppSettings.instance.carLinkSource = CarLinkSource.off;
    await CarLink.instance.restart();
  });
}
