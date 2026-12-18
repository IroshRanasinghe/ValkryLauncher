import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'extra_bridge.dart';
import 'native_bridge.dart';
import 'settings.dart';

/// The music volume: the level for the volume button's ring, the launcher's
/// own volume pop-up, and mute.
class VolumeControl {
  VolumeControl._();

  static const _levels = EventChannel('car_launcher/volumeLevel');
  static const _keys = MethodChannel('car_launcher/volumeKeys');

  /// Current level and the most it can be.
  static final level = ValueNotifier<(int, int)>((0, 15));

  /// The pop-up is showing.
  static final shown = ValueNotifier<bool>(false);

  /// Changes each time the pop-up should stay a little longer.
  static final touched = ValueNotifier<int>(0);

  static StreamSubscription<dynamic>? _sub;
  static bool? _own;

  /// Level before mute, for unmute.
  static int? _beforeMute;

  static void start() {
    _sub ??= _levels.receiveBroadcastStream().listen((e) {
      final m = e as Map<dynamic, dynamic>;
      level.value = (m['value'] as int, m['max'] as int);
      if (m['key'] == true) show();
    }, onError: (_) {});
    AppSettings.instance.addListener(_syncKeys);
    _syncKeys();
  }

  static void _syncKeys() {
    final on = AppSettings.instance.ownVolumePopup;
    if (on == _own) return;
    _own = on;
    _keys.invokeMethod<void>('own', {'on': on}).catchError((_) {});
  }

  /// Shows the pop-up, or keeps it up a little longer.
  static void show() {
    shown.value = true;
    touched.value++;
  }

  static void hide() => shown.value = false;

  static bool get muted => level.value.$1 == 0;

  /// Sets the level and shows the pop-up.
  static Future<void> set(int value, {bool popup = true}) async {
    final max = level.value.$2;
    final v = value.clamp(0, max);
    level.value = (v, max);
    if (popup) show();
    await Extra.setVolume(v);
  }

  /// Steps the level up or down from what Android has now.
  static Future<void> change(int steps, {bool popup = true}) async {
    final (v, max) = await Extra.volume();
    level.value = (v, max);
    await set(v + steps, popup: popup);
  }

  /// Mutes, or puts back the level from before.
  static Future<void> toggleMute({bool popup = true}) async {
    final (v, max) = await Extra.volume();
    level.value = (v, max);
    final next = muteTarget(v, max, _beforeMute);
    if (v > 0) _beforeMute = v;
    await set(next, popup: popup);
  }

  /// What mute or unmute sets the level to.
  @visibleForTesting
  static int muteTarget(int now, int max, int? before) {
    if (now > 0) return 0;
    final back = before ?? (max / 3).round();
    return back.clamp(1, math.max(1, max));
  }
}

/// What a two-finger move on the home screen asks for.
enum TwoFingerTrack { none, next, previous }

/// Follows the fingers on the home screen and turns a two-finger move into
/// volume steps (up and down, as the fingers go) or a track change (right or
/// left, when they lift). One-finger swipes are left alone.
class TwoFingers {
  /// How far two fingers go for one volume step.
  static const stepDistance = 36.0;

  /// How far two fingers go right or left to change the track.
  static const trackDistance = 110.0;

  /// How far they go before the direction is decided.
  static const _decide = 18.0;

  final _start = <int, Offset>{};
  final _now = <int, Offset>{};

  /// Two fingers took part since the first one went down: the one-finger
  /// swipe at the end of it isn't a swipe.
  bool used = false;

  bool _active = false;
  Axis? _axis;
  int _steps = 0;

  void down(int pointer, Offset at) {
    if (_now.isEmpty) {
      used = false;
      _active = false;
    }
    _now[pointer] = at;
    _start[pointer] = at;
    if (_now.length == 2) {
      // Both fingers start counting from here.
      _start
        ..clear()
        ..addAll(_now);
      used = true;
      _active = true;
      _axis = null;
      _steps = 0;
    } else if (_now.length > 2) {
      _active = false;
    }
  }

  /// The volume steps to apply now: up is more.
  int move(int pointer, Offset at) {
    if (!_now.containsKey(pointer)) return 0;
    _now[pointer] = at;
    if (!_active) return 0;
    final d = _moved;
    _axis ??= d.distance < _decide
        ? null
        : (d.dy.abs() > d.dx.abs() ? Axis.vertical : Axis.horizontal);
    if (_axis != Axis.vertical) return 0;
    final steps = (-d.dy / stepDistance).truncate();
    final change = steps - _steps;
    _steps = steps;
    return change;
  }

  /// A finger lifted. Returns a track change when two fingers went far
  /// enough right or left.
  TwoFingerTrack up(int pointer) {
    var track = TwoFingerTrack.none;
    if (_active && _now.length == 2 && _axis == Axis.horizontal) {
      final dx = _moved.dx;
      if (dx >= trackDistance) track = TwoFingerTrack.next;
      if (dx <= -trackDistance) track = TwoFingerTrack.previous;
    }
    if (_now.length <= 2) _active = false;
    _now.remove(pointer);
    _start.remove(pointer);
    return track;
  }

  /// How far the fingers went together, on average.
  Offset get _moved {
    var sum = Offset.zero;
    for (final e in _now.entries) {
      sum += e.value - (_start[e.key] ?? e.value);
    }
    return sum / _now.length.toDouble();
  }
}

/// Carries out a two-finger move on the home screen, as the settings allow.
class TwoFingerActions {
  TwoFingerActions._();

  static void volume(int steps) {
    if (steps == 0 || !AppSettings.instance.twoFingerVolume) return;
    unawaited(VolumeControl.change(steps));
  }

  static void track(TwoFingerTrack t) {
    if (t == TwoFingerTrack.none || !AppSettings.instance.twoFingerMusic) {
      return;
    }
    unawaited(
      NativeBridge.mediaCommand(t == TwoFingerTrack.next ? 'next' : 'previous'),
    );
  }
}
