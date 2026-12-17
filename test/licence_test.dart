import 'dart:async';
import 'dart:convert';

import 'package:car_launcher/main.dart';
import 'package:car_launcher/screens/home_screen.dart';
import 'package:car_launcher/screens/licence_screen.dart';
import 'package:car_launcher/screens/settings_screen.dart';
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/licence.dart';
import 'package:car_launcher/services/licence_code.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

/// A key pair made only for these tests.
final private = base64Url.encode(List.generate(32, (i) => i));
late final String public;

void main() {
  setUpAll(() async {
    await loadFonts();
    public = await publicKeyOf(private);
  });

  group('codes and keys', () {
    final code = unitCodeFor('unit-a');

    test('a code is 8 letters, the same each time, and differs per unit', () {
      expect(code, hasLength(8));
      expect(unitCodeFor('unit-a'), code);
      expect(unitCodeFor('unit-b'), isNot(code));
      expect(isUnitCode(groupCode(code).toLowerCase()), isTrue);
    });

    test('most typing mistakes in a code are noticed', () {
      var missed = 0;
      const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
      for (final l in letters.split('')) {
        if (l != code[2] && isUnitCode(code.replaceRange(2, 3, l))) missed++;
      }
      expect(missed, lessThan(6));
      expect(isUnitCode(''), isFalse);
    });

    Future<bool> fits(String k, {String? unit, String? key}) =>
        isLicenceKey(k, unitCode: unit ?? code, publicKey: key ?? public);

    test('a key fits its own unit only', () async {
      final key = await licenceKeyFor(code, private);
      expect(key, hasLength(licenceKeyLength));
      expect(await fits(key), isTrue);
      expect(await fits(key, unit: unitCodeFor('unit-b')), isFalse);
    });

    test('a key made with another private key is refused', () async {
      final forger = base64Url.encode(List.filled(32, 9));
      expect(await fits(await licenceKeyFor(code, forger)), isFalse);
    });

    test('what the app holds cannot make a key', () async {
      expect(public, isNot(private));
      expect(await fits(await licenceKeyFor(code, public)), isFalse);
    });

    test('a key still fits with dashes, spaces, line breaks and small '
        'letters', () async {
      final key = groupCode(await licenceKeyFor(code, private)).toLowerCase();
      final lines = '${key.substring(0, 60)}\n ${key.substring(60)}\r\n';
      expect(await fits(lines), isTrue);
    });

    test('any one wrong character makes a key not fit', () async {
      final key = await licenceKeyFor(code, private);
      for (var i = 0; i < key.length; i++) {
        final wrong = key.replaceRange(i, i + 1, key[i] == '0' ? '1' : '0');
        expect(await fits(wrong), isFalse, reason: 'character $i');
      }
    });

    test(
      'broken keys and a build without a public key refuse quietly',
      () async {
        final key = await licenceKeyFor(code, private);
        expect(await fits(''), isFalse);
        expect(await fits(key.substring(1)), isFalse);
        expect(await fits('${key}0'), isFalse);
        expect(await fits('U' * licenceKeyLength), isFalse);
        expect(await fits(key, key: ''), isFalse);
        expect(await fits(key, key: 'not a key'), isFalse);
      },
    );

    test('look-alike letters count as the digit', () {
      expect(cleanCode('o0-iIlL 1'), '0011111');
    });
  });

  group('trial clock', () {
    final day0 = DateTime(2026, 12, 20, 9);

    test('lasts seven days', () {
      final t = TrialClock()..update(day0);
      expect(t.daysLeft, 7);
      t.update(day0.add(const Duration(days: 6, hours: 23)));
      expect((t.daysLeft, t.over), (1, false));
      t.update(day0.add(const Duration(days: 7)));
      expect((t.daysLeft, t.over), (0, true));
    });

    test('starting with the clock at 1970 uses up nothing', () {
      final t = TrialClock()..update(DateTime(1970));
      expect(t.daysLeft, 7);
      t.update(day0);
      expect(t.daysLeft, 7);
      t.update(DateTime(2015));
      t.update(day0.add(const Duration(days: 1)));
      expect(t.daysLeft, 6);
    });

    test('a clock turned back or never set still counts running time', () {
      final t = TrialClock()..update(day0.add(const Duration(days: 5)));
      t.update(day0, ran: const Duration(days: 2));
      expect(t.daysLeft, 5);
      t.update(DateTime(1970), ran: const Duration(days: 5));
      expect(t.over, isTrue);
    });
  });

  group('in the launcher', () {
    final licence = Licence.instance;
    var now = DateTime(2026, 12, 20, 9);

    Future<void> boot() async {
      licence.setUpForTest(publicKey: public, now: () => now);
      await licence.load();
    }

    setUp(() async {
      now = DateTime(2026, 12, 20, 9);
      SharedPreferences.setMockInitialValues({
        'flutter.setupSeen': true,
        'flutter.setupPillHidden': true,
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('car_launcher/more'),
            (c) async => c.method == 'unitId' ? 'unit-a' : null,
          );
      await AppSettings.load();
    });
    tearDown(() => licence.setUpForTest(publicKey: '', now: DateTime.now));

    test('the trial carries on after a restart and then locks', () async {
      await boot();
      expect((licence.locked, licence.daysLeft), (false, 7));
      now = now.add(const Duration(days: 3));
      await boot();
      expect((licence.locked, licence.daysLeft), (false, 4));
      now = now.add(const Duration(days: 4));
      await boot();
      expect(licence.locked, isTrue);
    });

    test('running out does not lock until the car starts again', () async {
      await boot();
      now = now.add(const Duration(days: 8));
      expect(licence.locked, isFalse);
      await licence.carStarted();
      expect(licence.locked, isTrue);
    });

    test('the right key unlocks for good; a wrong one does nothing', () async {
      await boot();
      now = now.add(const Duration(days: 8));
      await licence.carStarted();
      final other = await licenceKeyFor(unitCodeFor('unit-b'), private);
      expect(await licence.enter(other), isFalse);
      expect(licence.locked, isTrue);
      final key = await licenceKeyFor(licence.unitCode, private);
      expect(await licence.enter(groupCode(key)), isTrue);
      expect((licence.locked, licence.licensed), (false, true));
      now = now.add(const Duration(days: 900));
      await boot();
      expect((licence.locked, licence.licensed), (false, true));
    });

    test('a settings backup holds no licence or trial', () async {
      await boot();
      await licence.enter(await licenceKeyFor(licence.unitCode, private));
      final json = AppSettings.instance.exportJson();
      for (final k in Licence.prefKeys) {
        expect(json, isNot(contains(k)));
      }
    });

    test(
      'copies without a public key have no limit while developing',
      () async {
        licence.setUpForTest(publicKey: '', now: () => now);
        await licence.load();
        await licence.carStarted();
        expect(licence.locked, isFalse);
      },
    );

    for (final size in const [
      Size(1544, 720),
      Size(1024, 600),
      Size(800, 480),
    ]) {
      testWidgets('licence screen at ${size.width.toInt()}', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await boot();
        now = now.add(const Duration(days: 8));
        await licence.carStarted();
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark(),
            home: const LicenceScreen(),
          ),
        );
        await tester.pump();
        expect(find.text(groupCode(licence.unitCode)), findsOneWidget);
        expect(find.text('All apps'), findsOneWidget);
        expect(find.text('Use another home screen'), findsOneWidget);
        expect(find.byTooltip('Back'), findsNothing);
        // The ways out must show without scrolling, also under an error.
        void waysOutShow() {
          for (final label in [
            'All apps',
            'Use another home screen',
            'Android settings',
          ]) {
            final button = find.ancestor(
              of: find.text(label),
              matching: find.bySubtype<OutlinedButton>(),
            );
            expect(
              tester.getRect(button).bottom,
              lessThanOrEqualTo(size.height - 8),
              reason: label,
            );
          }
        }

        waysOutShow();
        await tester.enterText(find.byType(TextField), 'abcd');
        await tester.tap(find.text('Unlock'));
        await tester.pump();
        await tester.pumpAndSettle();
        waysOutShow();
        expect(find.textContaining('doesn\'t fit'), findsOneWidget);
        expect(find.text('Open key file'), findsOneWidget);
        expect(find.text('Paste'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/licence_${size.width.toInt()}.png'),
        );
      });
    }

    testWidgets('the licence screen replaces home, and a key brings it back', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(1544, 720)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await boot();
      await tester.pumpWidget(const CarLauncherApp());
      await tester.pump();
      expect(find.byType(HomeScreen), findsOneWidget);
      // A page left open must not hide the licence screen.
      unawaited(
        appNavigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      now = now.add(const Duration(days: 8));
      await licence.carStarted();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byType(LicenceScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      final key = await licenceKeyFor(licence.unitCode, private);
      await tester.enterText(find.byType(TextField), key.toLowerCase());
      expect(find.text(groupCode(key)), findsOneWidget);
      await tester.tap(find.text('Unlock'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(LicenceScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      // The child lock complains when the whole app goes, as only tests do.
      tester.takeException();
      await tester.pump(const Duration(seconds: 30));
    });

    group('a key too long to type', () {
      late String key;
      String? file, clipboard;

      Future<void> show(WidgetTester tester) async {
        await boot();
        key = groupCode(await licenceKeyFor(licence.unitCode, private));
        final m = tester.binding.defaultBinaryMessenger;
        m.setMockMethodCallHandler(
          const MethodChannel('car_launcher/extra'),
          (c) async => c.method == 'openDocument' ? file : null,
        );
        m.setMockMethodCallHandler(
          SystemChannels.platform,
          (c) async => c.method == 'Clipboard.getData' && clipboard != null
              ? {'text': clipboard}
              : null,
        );
        addTearDown(() {
          m.setMockMethodCallHandler(SystemChannels.platform, null);
          m.setMockMethodCallHandler(
            const MethodChannel('car_launcher/extra'),
            null,
          );
        });
        await tester.pumpWidget(const MaterialApp(home: LicenceScreen()));
      }

      testWidgets('can be opened from a file', (tester) async {
        await show(tester);
        file = '$key\n';
        await tester.tap(find.text('Open key file'));
        await tester.pumpAndSettle();
        expect(licence.licensed, isTrue);
      });

      testWidgets('can be pasted', (tester) async {
        await show(tester);
        clipboard = key;
        await tester.tap(find.text('Paste'));
        await tester.pumpAndSettle();
        expect(licence.licensed, isTrue);
      });

      testWidgets('closing the file picker changes nothing', (tester) async {
        await show(tester);
        file = null;
        await tester.tap(find.text('Open key file'));
        await tester.pumpAndSettle();
        expect(licence.licensed, isFalse);
        expect(find.textContaining('doesn\'t fit'), findsNothing);
      });

      testWidgets('a file that holds something else says so', (tester) async {
        await show(tester);
        file = 'shopping list';
        await tester.tap(find.text('Open key file'));
        await tester.pumpAndSettle();
        expect(licence.licensed, isFalse);
        expect(find.textContaining('doesn\'t fit'), findsOneWidget);
      });
    });

    testWidgets('settings show the days left', (tester) async {
      await boot();
      now = now.add(const Duration(days: 5));
      await licence.carStarted();
      await tester.pumpWidget(
        const MaterialApp(home: SettingsScreen(section: SettingsSection.app)),
      );
      await tester.pump();
      expect(find.text('Free trial: 2 days left'), findsOneWidget);
    });
  });
}
