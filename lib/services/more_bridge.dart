import 'dart:async';

import 'package:flutter/services.dart';

class Contact {
  const Contact(this.name, this.number, {this.starred = false});

  final String name, number;
  final bool starred;

  Map<String, String> toMap() => {'name': name, 'number': number};
}

class RecentCall {
  const RecentCall(this.name, this.number, this.type, this.date);

  final String? name;
  final String number;

  /// Android's CallLog type: 1 incoming, 2 outgoing, 3 missed, 5 rejected.
  final int type;
  final DateTime date;

  bool get missed => type == 3 || type == 5;
}

/// A phone call shown by the dialer, with its own buttons.
class PhoneCall {
  PhoneCall({
    required this.key,
    required this.caller,
    required this.text,
    required this.actions,
    required this.inProgress,
  });

  final String key, caller, text;
  final List<String> actions;

  /// Connected (the dialer shows a running timer) rather than ringing.
  final bool inProgress;

  /// The dialer's own Answer / Hang up (or Decline) button, -1 when it has none.
  int get answerIndex => _find(RegExp(r'\b(answer|accept|pick ?up)\b'));
  int get hangUpIndex =>
      _find(RegExp(r'\b(hang ?up|end|decline|reject|dismiss)\b'));

  int _find(RegExp r) => actions.indexWhere((a) => r.hasMatch(a.toLowerCase()));

  factory PhoneCall.fromMap(Map<String, dynamic> m) => PhoneCall(
    key: m['key'] as String,
    caller: m['caller'] as String? ?? '',
    text: m['text'] as String? ?? '',
    actions: [for (final a in (m['actions'] as List? ?? const [])) '$a'],
    inProgress: m['chronometer'] == true,
  );
}

/// Talks to MoreChannel.kt.
class More {
  More._();

  static const _ch = MethodChannel('car_launcher/more');

  /// Lower ('duck') or pause ('pause') other apps' audio.
  static Future<void> holdAudio(String mode) =>
      _call<bool>('holdAudio', {'mode': mode});
  static Future<void> releaseAudio() => _call<bool>('releaseAudio');

  static Future<T?> _call<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null;
    }
  }

  // ---- Voice ----
  /// Opens the speech recogniser. Returns what was heard (best guesses
  /// first), an empty list when cancelled, or throws when the unit has no
  /// recogniser.
  static Future<List<String>> listen() async => [
    for (final s in await _call<List<dynamic>>('listen') ?? const []) '$s',
  ];

  // ---- Quick settings ----
  static Future<Map<String, dynamic>> quickState() async {
    final m = await _call<Map<dynamic, dynamic>>('quickState');
    return m == null ? {} : Map<String, dynamic>.from(m);
  }

  /// True when switched directly; false when the system panel was opened.
  static Future<bool> toggleWifi() async =>
      await _call<bool>('toggleWifi') ?? false;
  static Future<bool> toggleBluetooth() async =>
      await _call<bool>('toggleBluetooth') ?? false;
  static Future<void> openHotspot() => _call('openHotspot');
  static Future<void> openInternet() => _call('openInternet');
  static Future<bool> setDnd(bool on) async =>
      await _call<bool>('setDnd', {'on': on}) ?? false;

  // ---- Phone ----
  /// Null when the permission was refused.
  static Future<List<Contact>?> contacts() async {
    final raw = await _call<List<dynamic>>('contacts');
    if (raw == null) return null;
    return [
      for (final m in raw.cast<Map<dynamic, dynamic>>())
        Contact(
          m['name'] as String,
          m['number'] as String,
          starred: m['starred'] == true,
        ),
    ];
  }

  static Future<List<RecentCall>?> callLog() async {
    final raw = await _call<List<dynamic>>('callLog');
    if (raw == null) return null;
    return [
      for (final m in raw.cast<Map<dynamic, dynamic>>())
        RecentCall(
          m['name'] as String?,
          m['number'] as String,
          (m['type'] as num).toInt(),
          DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
        ),
    ];
  }

  static Future<bool> call(String number) async =>
      await _call<bool>('call', {'number': number}) ?? false;

  static Future<bool> callAction(String key, int index) async =>
      await _call<bool>('callAction', {'key': key, 'index': index}) ?? false;

  static Future<bool> openCall(String key) async =>
      await _call<bool>('openCall', {'key': key}) ?? false;

  static const _calls = EventChannel('car_launcher/calls');

  static final Stream<Map<String, dynamic>> calls = _calls
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map))
      .handleError((Object _) {})
      .asBroadcastStream();

  /// Android's ID for this app on this unit.
  static Future<String?> unitId() => _call<String>('unitId');

  // ---- Places ----
  static Future<bool> navigate(String query, {String? package}) async =>
      await _call<bool>('navigate', {'query': query, 'package': package}) ??
      false;

  static Future<bool> showPlace(
    double lat,
    double lng, {
    String label = 'Place',
    String? package,
  }) async =>
      await _call<bool>('showPlace', {
        'lat': lat,
        'lng': lng,
        'label': label,
        'package': package,
      }) ??
      false;

  static Future<bool> share(String text) async =>
      await _call<bool>('share', {'text': text}) ?? false;
}
