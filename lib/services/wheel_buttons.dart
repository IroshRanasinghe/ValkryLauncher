import 'dart:async';

import 'package:flutter/material.dart';

/// What a steering wheel button can do.
enum WheelAction {
  dashboard('Dashboard', 'Go to', Icons.home_rounded),
  nav('Navigation', 'Go to', Icons.navigation_rounded),
  music('Music', 'Go to', Icons.music_note_rounded),
  radio('Radio', 'Go to', Icons.radio_rounded),
  phone('Phone', 'Go to', Icons.phone_rounded),
  camera('Reverse camera', 'Go to', Icons.videocam_rounded),
  next('Next song/station', 'Sound', Icons.skip_next_rounded),
  previous('Previous song/station', 'Sound', Icons.skip_previous_rounded),
  playPause('Play/pause', 'Sound', Icons.play_arrow_rounded),
  volumeUp('Volume up', 'Sound', Icons.volume_up_rounded),
  volumeDown('Volume down', 'Sound', Icons.volume_down_rounded),
  mute('Mute', 'Sound', Icons.volume_off_rounded),
  answer('Answer', 'Calls', Icons.call_rounded),
  hangUp('Hang up', 'Calls', Icons.call_end_rounded),
  voice('Voice command', 'Other', Icons.mic_rounded),
  goHome('Navigate to Home', 'Other', Icons.home_work_rounded),
  goWork('Navigate to Work', 'Other', Icons.work_rounded),
  theme('Day/night', 'Other', Icons.brightness_6_rounded);

  const WheelAction(this.label, this.group, this.icon);
  final String label, group;
  final IconData icon;

  static WheelAction? byName(String? name) =>
      values.where((a) => a.name == name).firstOrNull;
}

/// Saved form of "open this app": the label is kept so the settings page can
/// name the app without loading the app list.
String wheelAppAction(String package, String label) => 'app:$package|$label';

/// The package and label of an "open this app" action, or null.
(String package, String label)? wheelApp(String? action) {
  if (action == null || !action.startsWith('app:')) return null;
  final rest = action.substring(4);
  final i = rest.indexOf('|');
  return i < 0 ? (rest, rest) : (rest.substring(0, i), rest.substring(i + 1));
}

String wheelActionLabel(String? action) =>
    wheelApp(action)?.$2 ?? WheelAction.byName(action)?.label ?? '–';

/// One steering wheel button. [press] and [hold] are a [WheelAction] name or
/// a [wheelAppAction].
class WheelButton {
  const WheelButton(this.id, this.name, {this.press, this.hold});

  /// "k87" (Android key code) or "s312" (scan code of an unknown key).
  final String id;
  final String name;
  final String? press, hold;

  Map<String, String> toMap() => {
    'id': id,
    'name': name,
    'press': ?press,
    'hold': ?hold,
  };

  factory WheelButton.fromMap(Map<dynamic, dynamic> m) => WheelButton(
    m['id'] as String,
    m['name'] as String,
    press: m['press'] as String?,
    hold: m['hold'] as String?,
  );
}

/// Names for the keys car players usually send.
const _keyNames = {
  3: 'Home',
  4: 'Back',
  5: 'Call',
  6: 'End call',
  19: 'Up',
  20: 'Down',
  21: 'Left',
  22: 'Right',
  23: 'OK',
  24: 'Volume up',
  25: 'Volume down',
  66: 'Enter',
  79: 'Phone / headset',
  82: 'Menu',
  84: 'Search',
  85: 'Play / pause',
  86: 'Stop',
  87: 'Next',
  88: 'Previous',
  89: 'Rewind',
  90: 'Fast forward',
  91: 'Mic mute',
  126: 'Play',
  127: 'Pause',
  164: 'Mute',
  166: 'Channel up',
  167: 'Channel down',
  187: 'Recent apps',
  209: 'Music',
  219: 'Assistant',
  231: 'Voice',
};

String wheelKeyName(int keyCode, int scanCode) =>
    _keyNames[keyCode] ?? 'Button ${keyCode == 0 ? scanCode : keyCode}';

/// Tells a press from a hold. A button without a hold action acts as soon as
/// it goes down; one with a hold action waits for the release or [holdTime].
class WheelPresser {
  WheelPresser(this.onFire);

  static const holdTime = Duration(milliseconds: 600);

  /// After this long a button counts as released even if the car player
  /// never said so.
  static const _lostUp = Duration(seconds: 3);

  final void Function(String id, bool hold) onFire;
  final _waiting = <String, Timer>{};
  final _down = <String, Timer>{};

  void down(String id, {required bool hasHold}) {
    if (_down.containsKey(id)) return;
    _down[id] = Timer(_lostUp, () => _down.remove(id));
    if (!hasHold) {
      onFire(id, false);
      return;
    }
    _waiting[id] = Timer(holdTime, () {
      _waiting.remove(id);
      onFire(id, true);
    });
  }

  void up(String id) {
    _down.remove(id)?.cancel();
    final w = _waiting.remove(id);
    if (w == null) return;
    w.cancel();
    onFire(id, false);
  }
}
