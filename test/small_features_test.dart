// Clearing codes only when parked, engine size, typed destinations and the
// stored fuel QR code.
import 'dart:io';

import 'package:car_launcher/screens/fuel_qr_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/screens/start_splash.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/place_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts); // real text widths

  late List<MethodCall> calls;

  Future<void> load(
    WidgetTester t, [
    Map<String, Object> prefs = const {},
    Object? Function(MethodCall)? answer,
  ]) async {
    calls = [];
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
    for (final ch in ['more', 'system', 'extra']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('car_launcher/$ch'),
        (call) async {
          calls.add(call);
          return answer?.call(call);
        },
      );
    }
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  group('clear codes', () {
    final link = CarLink.instance;
    tearDown(() {
      link.speed = null;
      DriveTracker.instance.speedKmh = 0;
    });

    testWidgets('refused while either speed says moving', (t) async {
      await load(t, {'carLinkSource': 'obd'}, (_) => '44');
      link.speed = 12;
      expect(link.parked, isFalse);
      expect(await link.clearCodes(), isFalse);
      link.speed = 0;
      DriveTracker.instance.speedKmh = 12;
      expect(link.parked, isFalse);
      expect(await link.clearCodes(), isFalse);
      expect(calls, isEmpty);

      DriveTracker.instance.speedKmh = 0;
      expect(await link.clearCodes(), isTrue);
      expect((calls.single.arguments as Map)['command'], '04');
    });

    testWidgets('the button says to stop first', (t) async {
      await load(t, {'carLinkSource': 'simulate'});
      link
        ..state = LinkState.connected
        ..rpm = 850
        ..codes = ['P0420'];
      DriveTracker.instance.speedKmh = 30;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: const SettingsScreen(section: SettingsSection.link),
        ),
      );
      await t.ensureVisible(find.text('Clear codes'));
      await t.tap(find.text('Clear codes'));
      await t.pump();
      expect(find.text('Clear fault codes?'), findsNothing);
      expect(find.text('Stop the car before clearing codes'), findsOneWidget);

      DriveTracker.instance.speedKmh = 0;
      await t.tap(find.text('Clear codes'));
      await t.pumpAndSettle();
      expect(find.text('Clear fault codes?'), findsOneWidget);
    });
  });

  testWidgets('engine size is saved and shown on the welcome screen', (
    t,
  ) async {
    await load(t, {'carYear': '2015'});
    await t.pumpWidget(
      const MaterialApp(home: SettingsScreen(section: SettingsSection.car)),
    );
    final row = find.widgetWithText(ListTile, 'Engine size');
    await t.ensureVisible(row);
    await t.tap(find.descendant(of: row, matching: find.text('Set')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '1500 cc');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(AppSettings.instance.engineSize, '1500 cc');

    await t.pumpWidget(const MaterialApp(home: StartSplash(seconds: 4)));
    await t.pump(const Duration(seconds: 3));
    expect(find.text('2015   ·   1500 cc'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  group('typed destination', () {
    Future<void> type(WidgetTester t, String text) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => searchPlace(c),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), text);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
    }

    testWidgets('goes to the navigation app', (t) async {
      await load(t, {'dock_nav': 'com.waze'}, (_) => true);
      await type(t, ' Galle Fort ');
      expect(calls.single.method, 'navigate');
      expect(calls.single.arguments, {
        'query': 'Galle Fort',
        'package': 'com.waze',
      });
    });

    testWidgets('nothing typed does nothing', (t) async {
      await load(t, {}, (_) => true);
      await type(t, '  ');
      expect(calls, isEmpty);
    });

    testWidgets('says so when there is no navigation app', (t) async {
      await load(t, {}, (_) => false);
      await type(t, 'Galle Fort');
      expect(find.text('No navigation app found'), findsOneWidget);
    });
  });

  group('fuel QR', () {
    testWidgets('choose, show and remove', (t) async {
      final path = File('assets/icons/music.png').absolute.path;
      await load(
        t,
        {},
        (c) => switch (c.method) {
          'pickFuelQr' => path,
          'deleteFile' => true,
          _ => null,
        },
      );
      await t.pumpWidget(const MaterialApp(home: FuelQrScreen()));
      await t.tap(find.text('Choose picture'));
      await t.pumpAndSettle();
      expect(AppSettings.instance.fuelQrPath, path);
      expect(find.byType(Image), findsOneWidget);

      await t.tap(find.byTooltip('Remove'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(AppSettings.instance.fuelQrPath, isNull);
      expect(calls.last.method, 'deleteFile');
      expect(find.text('Choose picture'), findsOneWidget);
    });

    testWidgets('stays out of backup files', (t) async {
      await load(t, {'fuelQrPath': '/x/fuelqr_1.img'});
      expect(AppSettings.instance.exportJson(), isNot(contains('fuelqr')));
    });
  });
}
