import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/camera_screen.dart';
import '../screens/start_splash.dart';
import 'app_nav.dart';
import 'extra_bridge.dart';
import 'more_bridge.dart';
import 'native_bridge.dart';
import 'reverse_watch.dart';
import 'settings.dart';
import 'voice.dart';
import 'wheel_buttons.dart';

/// Closes whatever is open over the dashboard. The reverse camera stays while
/// the car is reversing.
bool goToDashboard() {
  if (ReverseCamera.isOpen && ReverseWatch.instance.reversing) return false;
  // Units press Home by themselves as they wake: the welcome screen stays,
  // and the dashboard follows it.
  final splash = StartSplash.closed;
  if (splash != null) {
    unawaited(splash.then((_) => goToDashboard()));
    return true;
  }
  appNavigator.currentState?.popUntil((r) => r.isFirst);
  return true;
}

/// Carries out what a steering wheel button is set to do.
class WheelActions {
  WheelActions._();

  static final _calls = <String, PhoneCall>{};
  static StreamSubscription<Map<String, dynamic>>? _callSub;
  static StreamSubscription<NowPlaying>? _mediaSub;

  static void start() {
    _callSub ??= More.calls.listen(onCallEvent);
    // Keeps Android's current player known on every layout, so next /
    // previous work even where no music card is showing.
    _mediaSub ??= NativeBridge.nowPlaying.listen((_) {}, onError: (_) {});
  }

  @visibleForTesting
  static void onCallEvent(Map<String, dynamic> e) {
    final key = e['key'] as String;
    if (e['removed'] == true) {
      _calls.remove(key);
    } else {
      _calls[key] = PhoneCall.fromMap(e);
    }
  }

  /// Runs [action]. Returns what to tell the driver when it couldn't be done.
  static Future<String?> run(String action) async {
    final app = wheelApp(action);
    if (app != null) {
      return await _openApp(app.$1)
          ? null
          : '${app.$2} isn\'t installed any more';
    }
    final s = AppSettings.instance;
    switch (WheelAction.byName(action)) {
      case null:
        return null;
      case WheelAction.dashboard:
        await Extra.bringToFront();
        goToDashboard();
        return null;
      case WheelAction.nav:
        final pkg = s.dockApp('nav');
        return pkg != null && await _openApp(pkg)
            ? null
            : 'No navigation app found';
      case WheelAction.music:
        return _slot('music');
      case WheelAction.radio:
        return _slot('radio');
      case WheelAction.phone:
        return _slot('phone');
      case WheelAction.camera:
        await _openApp('builtin:camera');
        return null;
      case WheelAction.next:
        return _media('next');
      case WheelAction.previous:
        return _media('previous');
      case WheelAction.playPause:
        return _media('toggle');
      case WheelAction.volumeUp:
        await _volume(1);
        return null;
      case WheelAction.volumeDown:
        await _volume(-1);
        return null;
      case WheelAction.mute:
        await _mute();
        return null;
      case WheelAction.answer:
        return _call((c) => c.answerIndex, 'No call to answer');
      case WheelAction.hangUp:
        return _call((c) => c.hangUpIndex, 'No call to hang up');
      case WheelAction.voice:
        await Extra.bringToFront();
        final context = appNavigator.currentContext;
        if (context != null && context.mounted) await Voice.listen(context);
        return null;
      case WheelAction.goHome:
        return _navigate('home', s.homeAddress);
      case WheelAction.goWork:
        return _navigate('work', s.workAddress);
      case WheelAction.theme:
        final context = appNavigator.currentContext;
        if (context == null) return null;
        s.theme = Theme.of(context).brightness == Brightness.dark
            ? ThemeChoice.day
            : ThemeChoice.night;
        return null;
    }
  }

  /// The driver's dock app for [slot], or the launcher's own screen.
  static Future<String?> _slot(String slot) async {
    final pkg = AppSettings.instance.dockApp(slot);
    if (pkg == null || !await _openApp(pkg)) await _openApp('builtin:$slot');
    return null;
  }

  static Future<bool> _openApp(String package) async {
    if (!package.startsWith('builtin:')) return NativeBridge.launch(package);
    await Extra.bringToFront();
    // From the dashboard, so pressing again doesn't stack the same screen.
    return goToDashboard() ? NativeBridge.launch(package) : true;
  }

  static Future<String?> _media(String command) async =>
      await NativeBridge.mediaCommand(command) ? null : 'Nothing is playing';

  static int? _volumeBeforeMute;

  static Future<void> _volume(int change) async {
    final (v, max) = await Extra.volume();
    await Extra.setVolume((v + change).clamp(0, max));
  }

  static Future<void> _mute() async {
    final (v, max) = await Extra.volume();
    if (v > 0) {
      _volumeBeforeMute = v;
      await Extra.setVolume(0);
    } else {
      await Extra.setVolume((_volumeBeforeMute ?? max ~/ 3).clamp(0, max));
    }
  }

  static Future<String?> _call(
    int Function(PhoneCall) index,
    String none,
  ) async {
    // A ringing call first: it's the one that needs an answer.
    final calls = _calls.values.toList()
      ..sort((a, b) => (a.inProgress ? 1 : 0) - (b.inProgress ? 1 : 0));
    for (final c in calls) {
      final i = index(c);
      if (i >= 0) {
        await More.callAction(c.key, i);
        return null;
      }
    }
    return none;
  }

  static Future<String?> _navigate(String place, String address) async {
    final said = await Voice.run(NavigateTo(place));
    if (address.isEmpty) {
      // The message is only readable on the launcher's own screen.
      await Extra.bringToFront();
      return said;
    }
    return said.startsWith('No ') ? said : null;
  }
}
