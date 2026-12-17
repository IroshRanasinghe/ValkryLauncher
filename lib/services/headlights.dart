import 'dart:async';

import 'package:flutter/foundation.dart';

import 'car_link.dart';
import 'sense_bridge.dart';
import 'settings.dart';

/// Are the car's headlights on?
///
/// The car link knows on some cars (an "LT" in the door map or from the door
/// module). Otherwise the head unit usually reacts to the lights in some way;
/// which way is learnt once, see [findLightSignal].
class Headlights extends ChangeNotifier {
  Headlights._();

  static final instance = Headlights._();

  /// Null when there's no way to tell.
  bool? get on => CarLink.instance.lights ?? _unit;

  bool? _unit;
  bool? _last;
  Timer? _timer;
  String? _key;

  void start() {
    CarLink.instance.addListener(_changed);
    AppSettings.instance.addListener(_onSettings);
    _onSettings();
  }

  void _onSettings() {
    final key = AppSettings.instance.lightSignal?.key;
    if (key == _key) return;
    _key = key;
    _timer?.cancel();
    _timer = null;
    _unit = null;
    if (key != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => read());
      read();
    }
    _changed();
  }

  @visibleForTesting
  Future<void> read() async {
    final s = AppSettings.instance.lightSignal;
    if (s == null) return;
    String? v;
    try {
      v = await Sense.signal(s.key);
    } catch (_) {}
    if (AppSettings.instance.lightSignal?.key != s.key) return;
    _unit = v == s.on
        ? true
        : v == s.off
        ? false
        : null;
    _changed();
  }

  void _changed() {
    if (on == _last) return;
    _last = on;
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    _timer?.cancel();
    _timer = null;
    _key = null;
    _unit = _last = null;
    CarLink.instance.removeListener(_changed);
    AppSettings.instance.removeListener(_onSettings);
  }
}

typedef LightSignal = ({String key, String on, String off});

final _lightWords = RegExp(
  r'light|lamp|(^|[._:-])ill|night|head|beam',
  caseSensitive: false,
);

/// The head unit's value that followed the lights, from readings taken with
/// them off, on, off and on again. Null when nothing did.
LightSignal? findLightSignal(List<Map<String, String>> r) {
  if (r.length != 4) return null;
  final found = <LightSignal>[
    for (final key in r[0].keys)
      if (r.every((m) => m.containsKey(key)) &&
          r[0][key] == r[2][key] &&
          r[1][key] == r[3][key] &&
          r[0][key] != r[1][key] &&
          // The launcher and the driver change this one too.
          !key.endsWith(':screen_brightness') &&
          !key.endsWith(':screen_brightness_float'))
        (key: key, on: r[1][key]!, off: r[0][key]!),
  ];
  if (found.isEmpty) return null;
  int rank(LightSignal s) {
    final name = s.key.substring(s.key.indexOf(':') + 1);
    return (_lightWords.hasMatch(name) ? 0 : 2) +
        (s.on.length <= 5 && s.off.length <= 5 ? 0 : 1);
  }

  found.sort((a, b) {
    final d = rank(a) - rank(b);
    return d != 0 ? d : a.key.compareTo(b.key);
  });
  return found.first;
}
