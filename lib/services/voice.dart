import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'drive_tracker.dart';
import 'extra_bridge.dart';
import 'more_bridge.dart';
import 'native_bridge.dart';
import 'radio_service.dart';
import 'settings.dart';
import 'trip_log.dart';
import 'units.dart';

/// What a spoken sentence asks for.
sealed class VoiceCommand {
  const VoiceCommand();
}

class NavigateTo extends VoiceCommand {
  const NavigateTo(this.place);
  final String place;
}

class CallSomeone extends VoiceCommand {
  const CallSomeone(this.who);
  final String who;
}

class OpenApp extends VoiceCommand {
  const OpenApp(this.name);
  final String name;
}

class PlaySomething extends VoiceCommand {
  const PlaySomething(this.what);
  final String what;
}

class MediaKey extends VoiceCommand {
  const MediaKey(this.key);

  /// play, pause, next, previous
  final String key;
}

class Volume extends VoiceCommand {
  const Volume(this.change);

  /// +1 louder, -1 quieter, 0 mute
  final int change;
}

class SetTheme extends VoiceCommand {
  const SetTheme(this.theme);
  final ThemeChoice theme;
}

class FindCar extends VoiceCommand {
  const FindCar();
}

class ParkHere extends VoiceCommand {
  const ParkHere();
}

class SayLimit extends VoiceCommand {
  const SayLimit();
}

/// Understands simple English commands. Returns null when it can't.
VoiceCommand? parseVoice(String text) {
  var t = text.toLowerCase().trim().replaceAll(RegExp(r'[.,!?]'), '');
  t = t.replaceFirst(RegExp(r'^(hey|ok|okay)\s+(car|launcher)\s*'), '');
  t = t.replaceFirst(RegExp(r'^(please|can you|could you)\s+'), '');
  t = t.replaceFirst(RegExp(r'\s+please$'), '').trim();
  if (t.isEmpty) return null;

  RegExpMatch? m(String p) => RegExp(p).firstMatch(t);

  if (m(
        r'(where (did i|is my) (park|car)|find my car|where.s my car|parked car)',
      ) !=
      null) {
    return const FindCar();
  }
  if (m(
            r'^(save|remember|mark) (my )?(parking|where i parked|this spot|parking spot)',
          ) !=
          null ||
      t == 'i parked here') {
    return const ParkHere();
  }
  if (m(r'speed limit') != null) return const SayLimit();

  if (m(
        r'^(navigate|directions|take me|drive|go|get me)( me)?( to| home| back home)?\b',
      ) !=
      null) {
    final place = t
        .replaceFirst(
          RegExp(
            r'^(navigate|directions|take me|drive|go|get me)( me)?( back)?( to)?\s*',
          ),
          '',
        )
        .trim();
    if (place.isEmpty || place == 'home' || place == 'house') {
      return const NavigateTo('home');
    }
    if (place == 'work' || place == 'office') return const NavigateTo('work');
    return NavigateTo(place);
  }
  if (m(r'^(call|phone|dial|ring)\s+(.+)') case final x?) {
    return CallSomeone(x.group(2)!.replaceFirst(RegExp(r'^to\s+'), ''));
  }
  if (m(r'^(open|launch|start|show)\s+(.+)') case final x?) {
    return OpenApp(x.group(2)!.replaceFirst(RegExp(r'^the\s+'), ''));
  }
  if (m(r'^(pause|stop)( the)?( music| song| radio| playing)?$') != null) {
    return const MediaKey('pause');
  }
  if (m(r'^(next|skip)( song| track| station)?$') != null) {
    return const MediaKey('next');
  }
  if (m(r'^(previous|back|last)( song| track| station)?$') != null) {
    return const MediaKey('previous');
  }
  if (m(r'^(play|resume)( music| the music)?$') != null) {
    return const MediaKey('play');
  }
  if (m(r'^play\s+(.+)') case final x?) return PlaySomething(x.group(1)!);
  if (m(r'(volume up|louder|turn it up|increase volume)') != null) {
    return const Volume(1);
  }
  if (m(r'(volume down|quieter|softer|turn it down|decrease volume)') != null) {
    return const Volume(-1);
  }
  if (m(r'^(mute|silence)') != null) return const Volume(0);
  if (m(r'(night|dark) (mode|theme)') != null) {
    return const SetTheme(ThemeChoice.night);
  }
  if (m(r'(day|light) (mode|theme)') != null) {
    return const SetTheme(ThemeChoice.day);
  }
  if (m(r'auto(matic)? (mode|theme)') != null) {
    return const SetTheme(ThemeChoice.auto);
  }
  return null;
}

/// How well [name] matches what was said (0 = not at all).
int nameScore(String name, String said) {
  final n = name.toLowerCase(), s = said.toLowerCase().trim();
  if (n == s) return 100;
  if (n.startsWith(s)) return 80;
  if (n.split(RegExp(r'\s+')).contains(s)) return 70;
  if (n.contains(s)) return 50;
  final words = s.split(RegExp(r'\s+'));
  final hits = words.where((w) => w.length > 2 && n.contains(w)).length;
  return hits == 0 ? 0 : 20 + 10 * hits;
}

T? bestMatch<T>(Iterable<T> items, String Function(T) name, String said) {
  T? best;
  var score = 0;
  for (final i in items) {
    final sc = nameScore(name(i), said);
    if (sc > score) {
      score = sc;
      best = i;
    }
  }
  return best;
}

/// Listens, then does what was said.
class Voice {
  Voice._();

  static Future<void> listen(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String s) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text(s, style: const TextStyle(fontSize: 18))),
      );
    }

    List<String> heard;
    try {
      heard = await More.listen();
    } on PlatformException {
      say(
        'This unit has no voice typing. Install the Google app to use voice commands.',
      );
      return;
    }
    if (heard.isEmpty) return;
    for (final h in heard) {
      final cmd = parseVoice(h);
      if (cmd != null) {
        say(await run(cmd));
        return;
      }
    }
    say(
      'Sorry, "${heard.first}" isn\'t a command I know. Try "navigate home", '
      '"call …", "play Hiru FM" or "open Maps".',
    );
  }

  /// Carries out [cmd] and returns what to tell the driver.
  static Future<String> run(VoiceCommand cmd) async {
    final s = AppSettings.instance;
    switch (cmd) {
      case NavigateTo(:final place):
        final address = switch (place) {
          'home' => s.homeAddress,
          'work' => s.workAddress,
          _ => place,
        };
        if (address.isEmpty) {
          return 'Set your $place address first (Settings → Driving → Places).';
        }
        final ok = await More.navigate(address, package: _nav(s));
        return ok
            ? 'Navigating to ${place == address ? address : place}'
            : 'No navigation app found';
      case CallSomeone(:final who):
        final digits = who.replaceAll(RegExp(r'[^0-9+]'), '');
        if (digits.length >= 3 &&
            digits.length >= who.replaceAll(' ', '').length - 1) {
          await More.call(digits);
          return 'Calling $digits';
        }
        final fav = bestMatch(s.phoneFavourites, (f) => f['name'] ?? '', who);
        if (fav != null) {
          await More.call(fav['number']!);
          return 'Calling ${fav['name']}';
        }
        final contacts = await More.contacts();
        if (contacts == null) return 'Allow contacts to call by name';
        final c = bestMatch(contacts, (c) => c.name, who);
        if (c == null) return 'No contact called "$who"';
        await More.call(c.number);
        return 'Calling ${c.name}';
      case OpenApp(:final name):
        final apps = await NativeBridge.apps();
        final app = bestMatch(apps, (a) => a.label, name);
        if (app == null) return 'No app called "$name"';
        await NativeBridge.launch(app.package);
        return 'Opening ${app.label}';
      case PlaySomething(:final what):
        final fav = bestMatch(RadioService.favourites, (st) => st.name, what);
        if (fav != null) {
          await RadioService.play(fav);
          return 'Playing ${fav.name}';
        }
        try {
          final found = await RadioService.search(name: what);
          if (found.isNotEmpty) {
            await RadioService.play(found.first);
            return 'Playing ${found.first.name}';
          }
        } catch (_) {}
        return 'Couldn\'t find a station called "$what"';
      case MediaKey(:final key):
        final ok = await NativeBridge.mediaCommand(key);
        if (!ok && key == 'play') {
          final pkg = s.dockApp('music');
          if (pkg != null) await NativeBridge.launch(pkg);
        }
        return switch (key) {
          'pause' => 'Paused',
          'next' => 'Next',
          'previous' => 'Previous',
          _ => 'Playing',
        };
      case Volume(:final change):
        final (v, max) = await Extra.volume();
        final step = (max / 6).ceil();
        final nv = change == 0 ? 0 : (v + change * step).clamp(0, max);
        await Extra.setVolume(nv);
        return change == 0 ? 'Muted' : 'Volume ${(nv * 100 / max).round()}%';
      case SetTheme(:final theme):
        s.theme = theme;
        return switch (theme) {
          ThemeChoice.night => 'Night mode',
          ThemeChoice.day => 'Day mode',
          ThemeChoice.auto => 'Automatic day and night',
          ThemeChoice.followCar => 'Following the car\'s lights',
        };
      case FindCar():
        final p = TripLog.instance.parked;
        if (p == null) return 'I don\'t know where the car is parked yet';
        await More.showPlace(
          p.lat,
          p.lng,
          label: 'Parked car',
          package: _nav(s),
        );
        return 'Showing where you parked';
      case ParkHere():
        return TripLog.instance.parkHere()
            ? 'Parking spot saved'
            : 'No GPS position yet';
      case SayLimit():
        final l = DriveTracker.instance.activeLimit;
        return l <= 0
            ? 'No speed limit known here'
            : 'The limit is ${Units.speed(l)}';
    }
  }

  static String? _nav(AppSettings s) {
    final p = s.dockApp('nav');
    return p == null || p.startsWith('builtin:') ? null : p;
  }
}
