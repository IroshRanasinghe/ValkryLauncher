import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/wheel_buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('press and hold', () {
    late List<(String, bool)> fired;
    late WheelPresser p;
    setUp(() {
      fired = [];
      p = WheelPresser((id, hold) => fired.add((id, hold)));
    });

    testWidgets('without a hold action it acts on the way down', (t) async {
      p.down('k87', hasHold: false);
      expect(fired, [('k87', false)]);
      p.up('k87');
      await t.pump(const Duration(seconds: 1));
      expect(fired, hasLength(1));
    });

    testWidgets('a short press waits for the release', (t) async {
      p.down('k87', hasHold: true);
      await t.pump(const Duration(milliseconds: 599));
      expect(fired, isEmpty);
      p.up('k87');
      await t.pump(const Duration(seconds: 1));
      expect(fired, [('k87', false)]);
    });

    testWidgets('a hold fires once, at 600 ms', (t) async {
      p.down('k87', hasHold: true);
      await t.pump(const Duration(milliseconds: 600));
      expect(fired, [('k87', true)]);
      p.up('k87');
      expect(fired, hasLength(1));
    });

    testWidgets('repeated downs are one press', (t) async {
      p.down('k87', hasHold: false);
      p.down('k87', hasHold: false);
      p.down('k87', hasHold: false);
      expect(fired, hasLength(1));
      p.up('k87');
      p.down('k87', hasHold: false);
      expect(fired, hasLength(2));
      p.up('k87');
    });

    testWidgets('a lost release does not block the button for good', (t) async {
      p.down('k87', hasHold: false);
      await t.pump(const Duration(seconds: 4));
      p.down('k87', hasHold: false);
      expect(fired, hasLength(2));
      p.up('k87');
    });
  });

  group('saved buttons', () {
    Future<void> load(Map<String, Object> prefs) async {
      SharedPreferences.setMockInitialValues(prefs);
      await AppSettings.load();
    }

    test('start empty and round-trip', () async {
      await load({});
      expect(AppSettings.instance.wheelButtons, isEmpty);
      AppSettings.instance.wheelButtons = [
        const WheelButton('k87', 'Next', press: 'next', hold: 'app:a.b|Maps'),
        const WheelButton('s312', 'Button 312', hold: 'voice'),
      ];
      final b = AppSettings.instance.wheelButtons;
      expect(b.map((e) => e.id), ['k87', 's312']);
      expect(b[0].press, 'next');
      expect(b[0].hold, 'app:a.b|Maps');
      expect(b[1].press, isNull);
    });

    test('damaged data is an empty list', () async {
      for (final bad in ['not json', '{}', '[1]', '[{"id":5}]']) {
        await load({'flutter.wheelButtons': bad});
        expect(AppSettings.instance.wheelButtons, isEmpty, reason: bad);
      }
    });
  });

  test('names', () {
    expect(wheelKeyName(87, 0), 'Next');
    expect(wheelKeyName(0, 312), 'Button 312');
    expect(wheelKeyName(999, 12), 'Button 999');
    expect(wheelActionLabel('next'), 'Next song/station');
    expect(wheelActionLabel('app:a.b|Maps'), 'Maps');
    expect(wheelActionLabel(null), '–');
    expect(wheelActionLabel('gone'), '–');
  });
}
