// The "Where to?" card: Home and Work go to the saved addresses.
import 'package:car_launcher/screens/more_layouts.dart';
import 'package:car_launcher/screens/nearby_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/nearby.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<MethodCall> calls;

  Future<void> open(WidgetTester t, Map<String, Object> prefs) async {
    calls = [];
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
    for (final ch in ['more', 'system']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('car_launcher/$ch'),
        (call) async {
          calls.add(call);
          return true;
        },
      );
    }
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: WhereToCard())));
  }

  testWidgets('Home and Work navigate to the saved addresses', (t) async {
    await open(t, {
      'homeAddress': '12 Lake Road, Kandy',
      'workAddress': 'Fort, Colombo',
      'dock_nav': 'com.waze',
    });
    await t.tap(find.text('Home'));
    await t.tap(find.text('Work'));
    await t.pump();
    expect(calls.map((c) => c.method), ['navigate', 'navigate']);
    expect(calls.map((c) => (c.arguments as Map)['query']), [
      '12 Lake Road, Kandy',
      'Fort, Colombo',
    ]);
    expect((calls.first.arguments as Map)['package'], 'com.waze');
  });

  testWidgets('without an address, Home opens the Places settings', (t) async {
    await open(t, {});
    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    expect(
      t.widget<SettingsScreen>(find.byType(SettingsScreen)).section,
      SettingsSection.driving,
    );
  });

  testWidgets('Fuel opens the list of places nearby', (t) async {
    await open(t, {'homeAddress': '12 Lake Road, Kandy'});
    await t.tap(find.text('Fuel'));
    await t.pumpAndSettle();
    expect(
      t.widget<NearbyScreen>(find.byType(NearbyScreen)).kind,
      PlaceKind.fuel,
    );
    expect(find.textContaining('Waiting for the GPS'), findsOneWidget);
    await t.tap(find.text('Search in maps app'));
    expect((calls.single.arguments as Map)['query'], 'petrol station');
  });
}
