import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/wheel_bridge.dart';
import 'package:car_launcher/services/wheel_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  var enabled = false;
  var learning = false;
  List<Object?> keys = [];

  void mock(WidgetTester t) =>
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('car_launcher/wheel'),
        (c) async {
          switch (c.method) {
            case 'enabled':
              return enabled;
            case 'learn':
              learning = (c.arguments as Map)['on'] as bool;
            case 'setKeys':
              keys = (c.arguments as Map)['ids'] as List;
          }
          return null;
        },
      );

  Future<void> open(
    WidgetTester t, {
    List<WheelButton> buttons = const [],
  }) async {
    t.view.physicalSize = const Size(3088, 1440);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    AppSettings.instance.wheelButtons = buttons;
    learning = false;
    mock(t);
    await t.pumpWidget(
      const MaterialApp(home: SettingsScreen(section: SettingsSection.wheel)),
    );
    await t.pump();
  }

  void press(String id, int code) {
    for (final down in [true, false]) {
      WheelBridge.onKey({
        'id': id,
        'keyCode': code,
        'scanCode': 0,
        'down': down,
      });
    }
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('starts empty, and asks for the permission only when off', (
    t,
  ) async {
    enabled = false;
    await open(t);
    expect(find.textContaining('No buttons yet'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
    await t.tap(find.text('Turn on'));
    await settle(t);
    expect(find.textContaining('Allow restricted settings'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    enabled = true;
    await open(t);
    expect(find.text('Turn on'), findsNothing);
  });

  testWidgets('add a button with a press and a hold', (t) async {
    await open(t);
    await t.tap(find.text('Add button'));
    await settle(t);
    expect(learning, isTrue);
    press('k87', 87);
    await settle(t);
    expect(learning, isFalse);
    expect(find.text('Button received: Next'), findsOneWidget);
    await t.tap(find.text('Next song/station'));
    await t.pump();
    await t.tap(find.text('Hold (optional)'));
    await t.pump();
    await t.tap(find.text('Radio'));
    await t.pump();
    await t.tap(find.text('Save'));
    await settle(t);
    final b = AppSettings.instance.wheelButtons.single;
    expect((b.id, b.name, b.press, b.hold), ('k87', 'Next', 'next', 'radio'));
    expect(find.text('Next song/station'), findsOneWidget);
  });

  testWidgets('a known button opens for editing, and can be removed', (
    t,
  ) async {
    await open(t, buttons: [const WheelButton('k87', 'Next', press: 'voice')]);
    await t.tap(find.text('Add button'));
    await settle(t);
    press('k87', 87);
    await settle(t);
    expect(find.text('Voice command'), findsWidgets);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(AppSettings.instance.wheelButtons.single.press, 'voice');
    await t.tap(find.byTooltip('Remove Next'));
    await t.pump();
    expect(AppSettings.instance.wheelButtons, isEmpty);
  });

  testWidgets('says when no button arrives', (t) async {
    await open(t);
    await t.tap(find.text('Add button'));
    await settle(t);
    await t.pump(const Duration(seconds: 10));
    expect(find.text('No button received'), findsOneWidget);
    expect(learning, isFalse);
    await t.tap(find.text('Try again'));
    await t.pump();
    expect(learning, isTrue);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(learning, isFalse);
  });

  testWidgets('leaving for the dashboard ends the wait', (t) async {
    await open(t);
    await t.tap(find.text('Add button'));
    await settle(t);
    t.state<NavigatorState>(find.byType(Navigator)).popUntil((r) => r.isFirst);
    await settle(t);
    expect(learning, isFalse);
  });

  testWidgets('Android is told which keys to keep', (t) async {
    await open(t, buttons: [const WheelButton('k87', 'Next', press: 'next')]);
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('car_launcher/wheelKeys'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    WheelBridge.listen();
    await t.pump();
    expect(keys, ['k87']);
    AppSettings.instance.wheelButtons = [];
    await t.pump();
    expect(keys, isEmpty);
  });

  testWidgets('screenshots', (t) async {
    enabled = false;
    mock(t);
    await shoot(
      t,
      'settings_wheel',
      prefs: {
        'wheelButtons':
            '[{"id":"k87","name":"Next","press":"next"},'
            '{"id":"k209","name":"Music","press":"radio","hold":"music"},'
            '{"id":"s312","name":"Button 312","press":"app:a.b|Waze"}]',
      },
      screen: const SettingsScreen(section: SettingsSection.wheel),
    );
    await open(t, buttons: [const WheelButton('k87', 'Next', press: 'next')]);
    await t.tap(find.text('Next'));
    await settle(t);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/settings_wheel_action.png'),
    );
  });
}
