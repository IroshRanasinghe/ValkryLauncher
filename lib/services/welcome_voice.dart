import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'settings.dart';
import 'voice_pack.dart';

/// The recorded voice that speaks the welcome.
enum WelcomeSpeaker {
  woman('Woman', 'af_heart'),
  man('Man', 'am_fenrir');

  const WelcomeSpeaker(this.label, this.model);
  final String label;

  /// The voice in the model that recorded the clips (tool/voice/make_voice.py).
  final String model;
}

/// The short tune before the voice.
enum WelcomeChime {
  none('None'),
  twoTone('Two-tone'),
  rising('Rising'),
  soft('Soft');

  const WelcomeChime(this.label);
  final String label;
}

enum WelcomeGreeting {
  timeOfDay('By the time of day'),
  hello('Hello'),
  none('None');

  const WelcomeGreeting(this.label);
  final String label;
}

enum WelcomeCarLine {
  welcome('Welcome to your car'),
  welcomeBack('Welcome back to your car'),
  none('None');

  const WelcomeCarLine(this.label);
  final String label;
}

enum WelcomeEnding {
  safe('Have a safe journey.'),
  pleasant('Have a safe and pleasant journey.'),
  enjoy('Drive safely, and enjoy the ride.'),
  none('None');

  const WelcomeEnding(this.label);
  final String label;
}

/// How often an expiry reminder is spoken.
enum ReminderOften {
  countdown(
    'Countdown',
    'At 30 and 14 days, then every day in the last week and once it has passed',
  ),
  everyStart(
    'Every start',
    'Each time the car starts, from 30 days before the date',
  );

  const ReminderOften(this.label, this.help);
  final String label, help;
}

/// One check the voice can ask for before setting off.
class WelcomeCheck {
  const WelcomeCheck(this.id, this.label, this.text);

  /// Saved in the settings and part of the clip's name.
  final String id;

  /// What the settings screen calls it.
  final String label;

  /// What the voice says.
  final String text;
}

/// A car with its own recorded name.
class VoiceCar {
  const VoiceCar(this.id, this.name, {this.spoken, this.alias = const []});

  final String id;

  /// How it is written, e.g. "Toyota C-HR".
  final String name;

  /// How the voice should read it, when that differs from [name].
  final String? spoken;

  /// Other ways drivers write it.
  final List<String> alias;

  String get say => spoken ?? name;
}

/// Every sentence the welcome voice can say. Each is a recorded clip per
/// voice, `<id>.ogg` in its download (voice_pack.dart), made by
/// tool/voice/make_voice.py
/// from tool/voice/phrases.json, which test/welcome_voice_test.dart writes
/// from this list (`UPDATE_VOICE=1 flutter test test/welcome_voice_test.dart`).
class WelcomeScript {
  WelcomeScript._();

  static const greetings = {
    'g_morning': 'Good morning.',
    'g_afternoon': 'Good afternoon.',
    'g_evening': 'Good evening.',
    'g_hello': 'Hello.',
  };

  static const checksIntro = 'Before we set off, a quick check.';

  static const checks = [
    WelcomeCheck(
      'belt',
      'Fasten your seat belt',
      'Please fasten your seat belt.',
    ),
    WelcomeCheck(
      'everyone',
      'Everyone is wearing a seat belt',
      'Make sure everyone is wearing a seat belt.',
    ),
    WelcomeCheck(
      'children',
      'The children are safely seated',
      'Check that the children are safely seated.',
    ),
    WelcomeCheck(
      'doors',
      'All doors are closed',
      'Make sure all doors are closed.',
    ),
    WelcomeCheck('mirrors', 'Check your mirrors', 'Check your mirrors.'),
    WelcomeCheck(
      'handbrake',
      'Release the handbrake',
      'Release the handbrake.',
    ),
    WelcomeCheck('phone', 'Put your phone away', 'Put your phone away.'),
  ];

  static const defaultChecks = {'everyone', 'doors', 'handbrake'};

  /// Ready-made sets of checks, as a quick start.
  static const presets = {
    'Everyday': {'belt', 'doors', 'handbrake'},
    'Family': {'everyone', 'children', 'doors', 'handbrake'},
    'Careful': {'everyone', 'doors', 'mirrors', 'handbrake', 'phone'},
  };

  /// Cars common on Sri Lankan roads. Any other car is "your car".
  static const cars = [
    VoiceCar('toyota_aqua', 'Toyota Aqua'),
    VoiceCar('toyota_prius', 'Toyota Prius'),
    VoiceCar('toyota_vitz', 'Toyota Vitz'),
    VoiceCar('toyota_yaris', 'Toyota Yaris'),
    VoiceCar('toyota_axio', 'Toyota Axio', alias: ['corolla axio']),
    VoiceCar('toyota_premio', 'Toyota Premio'),
    VoiceCar('toyota_allion', 'Toyota Allion'),
    VoiceCar('toyota_corolla', 'Toyota Corolla'),
    VoiceCar(
      'toyota_chr',
      'Toyota C-HR',
      spoken: 'Toyota C H R',
      alias: ['chr'],
    ),
    VoiceCar('toyota_raize', 'Toyota Raize'),
    VoiceCar('toyota_roomy', 'Toyota Roomy'),
    VoiceCar('toyota_rush', 'Toyota Rush'),
    VoiceCar('toyota_hilux', 'Toyota Hilux'),
    VoiceCar('toyota_prado', 'Toyota Prado', alias: ['land cruiser prado']),
    VoiceCar('toyota_land_cruiser', 'Toyota Land Cruiser'),
    VoiceCar('honda_vezel', 'Honda Vezel'),
    VoiceCar('honda_fit', 'Honda Fit', alias: ['fit shuttle']),
    VoiceCar('honda_grace', 'Honda Grace'),
    VoiceCar('honda_civic', 'Honda Civic'),
    VoiceCar('honda_crv', 'Honda CR-V', spoken: 'Honda C R V', alias: ['crv']),
    VoiceCar('honda_insight', 'Honda Insight'),
    VoiceCar('suzuki_wagon_r', 'Suzuki Wagon R', alias: ['wagonr']),
    VoiceCar('suzuki_alto', 'Suzuki Alto'),
    VoiceCar('suzuki_swift', 'Suzuki Swift'),
    VoiceCar('suzuki_spacia', 'Suzuki Spacia'),
    VoiceCar('suzuki_celerio', 'Suzuki Celerio'),
    VoiceCar('suzuki_hustler', 'Suzuki Hustler'),
    VoiceCar('suzuki_every', 'Suzuki Every'),
    VoiceCar('nissan_leaf', 'Nissan Leaf'),
    VoiceCar(
      'nissan_x_trail',
      'Nissan X-Trail',
      spoken: 'Nissan X Trail',
      alias: ['xtrail'],
    ),
    VoiceCar('nissan_note', 'Nissan Note'),
    VoiceCar('nissan_sunny', 'Nissan Sunny'),
    VoiceCar('nissan_dayz', 'Nissan Dayz'),
    VoiceCar('mitsubishi_outlander', 'Mitsubishi Outlander'),
    VoiceCar('mitsubishi_montero', 'Mitsubishi Montero'),
    VoiceCar('mazda_axela', 'Mazda Axela'),
    VoiceCar('perodua_axia', 'Perodua Axia'),
    VoiceCar('perodua_bezza', 'Perodua Bezza'),
    VoiceCar('kia_picanto', 'Kia Picanto'),
    VoiceCar('kia_sportage', 'Kia Sportage'),
    VoiceCar('hyundai_tucson', 'Hyundai Tucson'),
    VoiceCar('micro_panda', 'Micro Panda'),
    VoiceCar('bmw', 'BMW', spoken: 'B M W'),
    VoiceCar(
      'mercedes',
      'Mercedes-Benz',
      spoken: 'Mercedes Benz',
      alias: ['benz', 'mercedes'],
    ),
    VoiceCar('audi', 'Audi'),
  ];

  /// Every clip id and what it says, in the order they are listed.
  static Map<String, String> get phrases => {
    ...greetings,
    'car_welcome': 'Welcome to your car.',
    'car_back': 'Welcome back to your car.',
    for (final c in cars) ...{
      'car_welcome_${c.id}': 'Welcome to your ${c.say}.',
      'car_back_${c.id}': 'Welcome back to your ${c.say}.',
    },
    'checks_intro': checksIntro,
    for (final c in checks) 'check_${c.id}': c.text,
    for (final e in WelcomeEnding.values)
      if (e != WelcomeEnding.none) 'end_${e.name}': e.label,
    for (final p in papers) ...{
      for (var d = SpokenReminders.window; d >= 2; d--)
        'paper_${p.id}_$d': 'Your ${_paperName(p)} expires in $d days.',
      'paper_${p.id}_1': 'Your ${_paperName(p)} expires tomorrow.',
      'paper_${p.id}_0': 'Your ${_paperName(p)} expires today.',
      'paper_${p.id}_expired':
          'Your ${_paperName(p)} has expired. Please renew it soon.',
    },
  };

  static String _paperName(Paper p) => p.label.toLowerCase();

  static String _plain(String s) =>
      s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  /// The recorded car for what the driver typed (brand and model), or null.
  static VoiceCar? carFor(String brand, String model) {
    final full = _plain('$brand $model');
    final m = _plain(model);
    if (full.isEmpty) return null;
    for (final c in cars) {
      final names = [c.name, ...c.alias].map(_plain);
      if (names.any((n) => n == full)) return c;
    }
    // Only the model, or the brand written another way ("Toyota Aqua S").
    for (final c in cars) {
      final names = [c.name, ...c.alias].map(_plain);
      final short = _plain(c.name.split(' ').skip(1).join(' '));
      if (m.isNotEmpty && (m == short || names.contains(m))) return c;
      if (names.any((n) => full.startsWith(n))) return c;
    }
    return null;
  }

  /// The clips to play, in order, for these choices at time [now].
  static List<String> clips({
    required WelcomeGreeting greeting,
    required WelcomeCarLine carLine,
    required Set<String> checks,
    required WelcomeEnding ending,
    required String brand,
    required String model,
    required DateTime now,
    List<String> reminders = const [],
  }) {
    final out = <String>[];
    switch (greeting) {
      case WelcomeGreeting.timeOfDay:
        // Units without a clock battery start in 1970 or so until online.
        if (now.year < 2024) {
          out.add('g_hello');
        } else if (now.hour >= 4 && now.hour < 12) {
          out.add('g_morning');
        } else if (now.hour >= 12 && now.hour < 17) {
          out.add('g_afternoon');
        } else {
          out.add('g_evening');
        }
      case WelcomeGreeting.hello:
        out.add('g_hello');
      case WelcomeGreeting.none:
        break;
    }
    if (carLine != WelcomeCarLine.none) {
      final kind = carLine == WelcomeCarLine.welcome ? 'welcome' : 'back';
      final car = carFor(brand, model);
      out.add(car == null ? 'car_$kind' : 'car_${kind}_${car.id}');
    }
    final picked = [
      for (final c in WelcomeScript.checks)
        if (checks.contains(c.id)) 'check_${c.id}',
    ];
    if (picked.isNotEmpty) out.addAll(['checks_intro', ...picked]);
    out.addAll(reminders);
    if (ending != WelcomeEnding.none) out.add('end_${ending.name}');
    return out;
  }

  /// What [clips] say, as one line of text.
  static String text(List<String> clips) =>
      clips.map((c) => phrases[c] ?? '').where((t) => t.isNotEmpty).join(' ');
}

/// Expiry reminders spoken in the welcome (car papers, [papers]).
class SpokenReminders {
  SpokenReminders._();

  /// Reminders start this many days before the date (one recording a day).
  static const window = 30;

  /// The clip for [daysLeft], or null when it is too far off to speak.
  static String? clipFor(Paper p, int daysLeft) {
    if (daysLeft > window) return null;
    return daysLeft < 0 ? 'paper_${p.id}_expired' : 'paper_${p.id}_$daysLeft';
  }

  /// Countdown steps: 30 and 14 days, then each day from 7.
  static int _step(int daysLeft) => daysLeft > 14
      ? 30
      : daysLeft > 7
      ? 14
      : 7;

  /// Whether to speak a reminder [daysLeft] days before its date, given
  /// when it was last spoken ([lastDay], with [lastLeft] days then left).
  static bool due({
    required int daysLeft,
    required ReminderOften often,
    required DateTime today,
    DateTime? lastDay,
    int? lastLeft,
  }) {
    if (daysLeft > window) return false;
    if (often == ReminderOften.everyStart) return true;
    if (lastDay == null || lastLeft == null) return true;
    // The date was changed (renewed and set again), or a new step reached.
    if (daysLeft > lastLeft) return true;
    if (_step(daysLeft) != _step(lastLeft)) return true;
    // In the last week and after the date: once a day.
    return daysLeft <= 7 &&
        DateUtils.dateOnly(lastDay) != DateUtils.dateOnly(today);
  }

  /// When the first reminder for [daysLeft] will be spoken, in words.
  static String when(int daysLeft, ReminderOften often) {
    if (daysLeft < 0) {
      return often == ReminderOften.everyStart
          ? 'Has passed: spoken at every start'
          : 'Has passed: spoken once a day';
    }
    if (daysLeft <= window) {
      return often == ReminderOften.everyStart
          ? 'Spoken at every start'
          : 'Reminding now';
    }
    final wait = daysLeft - window;
    return 'Starts in $wait ${wait == 1 ? 'day' : 'days'} '
        '($window days before the date)';
  }

  /// The papers to remind about now, soonest first, as clip ids.
  static List<(Paper, String)> now([DateTime? at]) {
    final s = AppSettings.instance;
    if (!s.spokenReminders) return const [];
    final today = at ?? DateTime.now();
    final out = <(Paper, int, String)>[];
    for (final p in papers) {
      if (!s.paperSpoken(p)) continue;
      final left = s.paperDaysLeft(p, today);
      if (left == null) continue;
      final clip = clipFor(p, left);
      if (clip == null) continue;
      final last = s.paperLastSpoken(p);
      if (!due(
        daysLeft: left,
        often: s.reminderOften,
        today: today,
        lastDay: last?.$1,
        lastLeft: last?.$2,
      )) {
        continue;
      }
      out.add((p, left, clip));
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final r in out) (r.$1, r.$3)];
  }

  /// Notes that these reminders were heard today.
  static void heard(List<Paper> said, [DateTime? at]) {
    final s = AppSettings.instance;
    final today = at ?? DateTime.now();
    for (final p in said) {
      final left = s.paperDaysLeft(p, today);
      if (left != null) s.setPaperLastSpoken(p, today, left);
    }
  }
}

/// Plays the welcome: the chime, then the recorded sentences one after
/// another. Never over music, the radio or a call; a tap stops it.
class WelcomeVoice {
  WelcomeVoice._();

  static const _channel = MethodChannel('car_launcher/voice');

  /// Pause after the chime and between sentences, as in the native player.
  static const chimeGap = Duration(milliseconds: 350);
  static const sentenceGap = Duration(milliseconds: 250);

  /// True while the voice (or its chime) is playing.
  static final speaking = ValueNotifier<bool>(false);

  /// The whole welcome for the current settings at time [now], with the
  /// reminders due then, as "Hear it" plays it.
  static List<String> clipsNow([DateTime? now, List<String>? reminders]) {
    final s = AppSettings.instance;
    final r = reminders ?? [for (final x in SpokenReminders.now(now)) x.$2];
    return WelcomeScript.clips(
      reminders: r,
      greeting: s.welcomeGreeting,
      carLine: s.welcomeCarLine,
      checks: s.welcomeChecks,
      ending: s.welcomeEnding,
      brand: s.carBrand,
      model: s.carModelName,
      now: now ?? DateTime.now(),
    );
  }

  static String _chime(WelcomeChime c) => 'assets/voice/chime_${c.name}.ogg';

  static Map<String, int>? _chimeLengths;
  static (String, Map<String, int>)? _voiceLengths;

  static Map<String, int> _ms(String json) => {
    for (final e in (jsonDecode(json) as Map<String, dynamic>).entries)
      e.key: (e.value as num).toInt(),
  };

  /// Forget the lengths read before (a new voice was downloaded).
  static void forgetLengths() => _voiceLengths = null;

  /// Milliseconds of each chime (in the app) and of each clip of the
  /// downloaded voice (its lengths.json).
  static Future<(Map<String, int>, Map<String, int>)> _loadLengths(
    WelcomeSpeaker speaker,
  ) async {
    try {
      _chimeLengths ??= _ms(
        await rootBundle.loadString('assets/voice/chimes.json'),
      );
    } catch (_) {
      _chimeLengths = {};
    }
    final folder = await VoicePack.folder(speaker);
    if (folder == null) return (_chimeLengths!, const <String, int>{});
    if (_voiceLengths?.$1 != folder) {
      try {
        _voiceLengths = (
          folder,
          _ms(await File('$folder/lengths.json').readAsString()),
        );
      } catch (_) {
        _voiceLengths = (folder, const {});
      }
    }
    return (_chimeLengths!, _voiceLengths!.$2);
  }

  /// About how long the welcome takes with the current settings.
  static Future<Duration> length() async {
    final s = AppSettings.instance;
    final (chimes, voice) = await _loadLengths(s.welcomeSpeaker);
    final clips = clipsNow();
    var ms = 0;
    for (final c in clips) {
      ms += voice[c] ?? 0;
    }
    if (clips.length > 1) ms += sentenceGap.inMilliseconds * (clips.length - 1);
    if (s.welcomeChime != WelcomeChime.none) {
      ms += (chimes[s.welcomeChime.name] ?? 0) + chimeGap.inMilliseconds;
    }
    return Duration(milliseconds: ms);
  }

  /// Speaks the welcome, with any expiry reminders that are due. When the
  /// welcome is off, due reminders are still spoken. [preview]: the
  /// settings' "Hear it": also when switched off, and the reminders don't
  /// count as heard. Never over other sound. Returns what happened: 'done',
  /// 'stopped', 'busy' (music, radio or a call), 'missing' (the voice is
  /// not downloaded yet) or 'off'.
  static Future<String> play({bool preview = false}) async {
    final s = AppSettings.instance;
    final due = SpokenReminders.now();
    final reminders = [for (final x in due) x.$2];
    final List<String> clips;
    if (s.welcomeVoice || preview) {
      clips = WelcomeScript.clips(
        greeting: s.welcomeGreeting,
        carLine: s.welcomeCarLine,
        checks: s.welcomeChecks,
        ending: s.welcomeEnding,
        brand: s.carBrand,
        model: s.carModelName,
        now: DateTime.now(),
        reminders: reminders,
      );
    } else {
      clips = reminders;
    }
    if (clips.isEmpty && (!preview || s.welcomeChime == WelcomeChime.none)) {
      return 'off';
    }
    final r = await speak(clips, chime: preview || !_chimedJustNow);
    if (!preview && (r == 'done' || r == 'stopped')) {
      SpokenReminders.heard([for (final x in due) x.$1]);
    }
    return r;
  }

  static DateTime? _chimedAt;

  /// True when the welcome screen's chime played a moment ago: the voice
  /// that follows it then starts without one.
  static bool get _chimedJustNow {
    final t = _chimedAt;
    return t != null &&
        DateTime.now().difference(t) < const Duration(minutes: 1);
  }

  @visibleForTesting
  static void forgetChime() => _chimedAt = null;

  /// Plays only the chosen chime, as the welcome screen comes up. Needs no
  /// downloaded voice. Same answers as [speak], 'off' when the chime is None.
  static Future<String> chime() async {
    final c = AppSettings.instance.welcomeChime;
    if (c == WelcomeChime.none) return 'off';
    _chimedAt = DateTime.now();
    return _play([_chime(c)], chime: false);
  }

  /// Plays [clips] in the chosen voice, after the chime unless [chime] is
  /// false. 'missing' when the voice isn't downloaded yet: then nothing
  /// plays, not even the chime.
  static Future<String> speak(List<String> clips, {bool chime = true}) async {
    final s = AppSettings.instance;
    final folder = await VoicePack.folder(s.welcomeSpeaker);
    if (folder == null) {
      unawaited(VoicePack.ensure());
      return 'missing';
    }
    final withChime = chime && s.welcomeChime != WelcomeChime.none;
    return _play([
      if (withChime) _chime(s.welcomeChime),
      for (final c in clips) '$folder/$c.ogg',
    ], chime: withChime);
  }

  static Future<String> _play(List<String> files, {required bool chime}) async {
    final s = AppSettings.instance;
    speaking.value = true;
    try {
      final r = await _channel.invokeMethod<String>('speak', {
        'files': files,
        'volume': s.welcomeVolume / 100,
        'chime': chime,
        'chimeGap': chimeGap.inMilliseconds,
        'gap': sentenceGap.inMilliseconds,
      });
      return r ?? 'done';
    } on PlatformException {
      return 'busy';
    } on MissingPluginException {
      return 'off';
    } finally {
      speaking.value = false;
    }
  }

  static DateTime? _stoppedAt;

  /// True just after a tap stopped the voice: the same tap on "Stop" must
  /// not start it again.
  static bool get justStopped {
    final t = _stoppedAt;
    return t != null &&
        DateTime.now().difference(t) < const Duration(milliseconds: 600);
  }

  /// Stops the voice straight away.
  static Future<void> stop() async {
    if (!speaking.value) return;
    speaking.value = false;
    _stoppedAt = DateTime.now();
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Tests and other platforms.
    }
  }
}
