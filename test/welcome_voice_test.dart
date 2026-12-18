import 'dart:convert';
import 'dart:io';

import 'package:car_launcher/services/settings.dart' show papers;
import 'package:car_launcher/services/welcome_voice.dart';
import 'package:flutter_test/flutter_test.dart';

/// tool/voice/phrases.json is what make_voice.py records. Write it again
/// after changing a sentence: UPDATE_VOICE=1 flutter test test/welcome_voice_test.dart
void main() {
  final phrasesFile = File('tool/voice/phrases.json');

  String phrasesJson() =>
      '${const JsonEncoder.withIndent('  ').convert({
        'voices': {for (final v in WelcomeSpeaker.values) v.name: v.model},
        'chimes': [for (final c in WelcomeChime.values)
          if (c != WelcomeChime.none) c.name],
        'phrases': WelcomeScript.phrases,
      })}\n';

  test('phrases.json matches the script', () {
    if (Platform.environment['UPDATE_VOICE'] == '1') {
      phrasesFile.createSync(recursive: true);
      phrasesFile.writeAsStringSync(phrasesJson());
    }
    expect(
      phrasesFile.readAsStringSync(),
      phrasesJson(),
      reason:
          'Run UPDATE_VOICE=1 flutter test test/welcome_voice_test.dart, '
          'then tool/voice/make_voice.py',
    );
  });

  test('every sentence is recorded in every voice', () {
    // The recordings are kept out of git (they ship as downloads); checked
    // only where they've been made.
    final recorded = Directory('tool/voice/clips').existsSync();
    final missing = [
      if (recorded)
        for (final v in WelcomeSpeaker.values)
          for (final id in WelcomeScript.phrases.keys)
            if (!File('tool/voice/clips/${v.name}/$id.ogg').existsSync())
              '${v.name}/$id',
      for (final c in WelcomeChime.values)
        if (c != WelcomeChime.none &&
            !File('assets/voice/chime_${c.name}.ogg').existsSync())
          'chime_${c.name}',
    ];
    expect(missing, isEmpty, reason: 'Run tool/voice/make_voice.py');
  });

  group('car names', () {
    VoiceCar? car(String brand, String model) =>
        WelcomeScript.carFor(brand, model);

    test('brand and model', () {
      expect(car('Toyota', 'Aqua')?.id, 'toyota_aqua');
      expect(car('toyota', 'AQUA')?.id, 'toyota_aqua');
    });
    test('model only, or written another way', () {
      expect(car('', 'Aqua')?.id, 'toyota_aqua');
      expect(car('Toyota', 'Aqua S')?.id, 'toyota_aqua');
      expect(car('Honda', 'CRV')?.id, 'honda_crv');
      expect(car('Suzuki', 'WagonR')?.id, 'suzuki_wagon_r');
      expect(car('Toyota', 'Land Cruiser Prado')?.id, 'toyota_prado');
      expect(car('Mercedes-Benz', '')?.id, 'mercedes');
    });
    test('unknown or empty', () {
      expect(car('', ''), isNull);
      expect(car('Tesla', 'Model 3'), isNull);
    });
  });

  group('what it says', () {
    List<String> clips({
      WelcomeGreeting greeting = WelcomeGreeting.timeOfDay,
      WelcomeCarLine carLine = WelcomeCarLine.welcome,
      Set<String> checks = const {'doors', 'everyone'},
      WelcomeEnding ending = WelcomeEnding.safe,
      String brand = 'Toyota',
      String model = 'Aqua',
      DateTime? now,
    }) => WelcomeScript.clips(
      greeting: greeting,
      carLine: carLine,
      checks: checks,
      ending: ending,
      brand: brand,
      model: model,
      now: now ?? DateTime(2026, 12, 18, 9),
    );

    test('the whole welcome, checks in their usual order', () {
      expect(clips(), [
        'g_morning',
        'car_welcome_toyota_aqua',
        'checks_intro',
        'check_everyone',
        'check_doors',
        'end_safe',
      ]);
      expect(
        WelcomeScript.text(clips()),
        'Good morning. Welcome to your Toyota Aqua. Before we set off, a '
        'quick check. Make sure everyone is wearing a seat belt. Make sure '
        'all doors are closed. Have a safe journey.',
      );
    });

    test('greeting by the hour, Hello when the clock is wrong', () {
      expect(clips(now: DateTime(2026, 1, 1, 13)).first, 'g_afternoon');
      expect(clips(now: DateTime(2026, 1, 1, 19)).first, 'g_evening');
      expect(clips(now: DateTime(2026, 1, 1, 2)).first, 'g_evening');
      expect(clips(now: DateTime(1970, 1, 1, 9)).first, 'g_hello');
    });

    test('an unknown car is "your car"; nothing left out stays out', () {
      expect(
        clips(
          brand: 'Tesla',
          model: 'Model 3',
          carLine: WelcomeCarLine.welcomeBack,
          greeting: WelcomeGreeting.none,
          checks: {},
          ending: WelcomeEnding.none,
        ),
        ['car_back'],
      );
    });

    test('every clip it can pick has a sentence', () {
      final all = WelcomeScript.phrases.keys.toSet();
      for (final g in WelcomeGreeting.values) {
        for (final c in WelcomeCarLine.values) {
          for (final e in WelcomeEnding.values) {
            final ids = clips(
              greeting: g,
              carLine: c,
              ending: e,
              checks: {for (final c in WelcomeScript.checks) c.id},
            );
            expect(all.containsAll(ids), isTrue, reason: '$ids');
          }
        }
      }
    });
  });

  group('expiry reminders', () {
    final today = DateTime(2026, 12, 18);
    final insurance = papers.firstWhere((p) => p.id == 'insurance');

    bool due(
      int left, {
      ReminderOften often = ReminderOften.countdown,
      DateTime? lastDay,
      int? lastLeft,
    }) => SpokenReminders.due(
      daysLeft: left,
      often: often,
      today: today,
      lastDay: lastDay,
      lastLeft: lastLeft,
    );

    test('a sentence for each day, today and after the date', () {
      expect(SpokenReminders.clipFor(insurance, 31), isNull);
      expect(SpokenReminders.clipFor(insurance, 30), 'paper_insurance_30');
      expect(SpokenReminders.clipFor(insurance, 0), 'paper_insurance_0');
      expect(SpokenReminders.clipFor(insurance, -3), 'paper_insurance_expired');
      expect(
        WelcomeScript.phrases['paper_insurance_14'],
        'Your insurance expires in 14 days.',
      );
      expect(
        WelcomeScript.phrases['paper_licence_1'],
        'Your revenue licence expires tomorrow.',
      );
    });

    test('countdown: once at 30 and 14, then daily in the last week', () {
      expect(due(31), isFalse);
      expect(due(30), isTrue);
      // A start missed on day 30 is caught up.
      expect(due(27), isTrue);
      final yesterday = today.subtract(const Duration(days: 1));
      expect(due(29, lastDay: yesterday, lastLeft: 30), isFalse);
      expect(due(14, lastDay: yesterday, lastLeft: 29), isTrue);
      expect(due(10, lastDay: yesterday, lastLeft: 14), isFalse);
      expect(due(7, lastDay: yesterday, lastLeft: 10), isTrue);
      expect(due(6, lastDay: yesterday, lastLeft: 7), isTrue);
      expect(due(6, lastDay: today, lastLeft: 6), isFalse);
      expect(due(-2, lastDay: yesterday, lastLeft: -1), isTrue);
    });

    test('a new date starts again', () {
      final yesterday = today.subtract(const Duration(days: 1));
      expect(due(30, lastDay: yesterday, lastLeft: -5), isTrue);
    });

    test('every start: each time while 30 days or less', () {
      expect(
        due(20, often: ReminderOften.everyStart, lastDay: today, lastLeft: 20),
        isTrue,
      );
      expect(due(40, often: ReminderOften.everyStart), isFalse);
    });

    test('reminders come before the ending', () {
      final ids = WelcomeScript.clips(
        greeting: WelcomeGreeting.none,
        carLine: WelcomeCarLine.none,
        checks: const {},
        ending: WelcomeEnding.safe,
        brand: '',
        model: '',
        now: today,
        reminders: const ['paper_insurance_14'],
      );
      expect(ids, ['paper_insurance_14', 'end_safe']);
    });
  });
}
