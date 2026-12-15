import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_nav.dart';
import 'native_bridge.dart';
import 'settings.dart';
import 'wheel_actions.dart';
import 'wheel_buttons.dart';

/// Steering wheel buttons: talks to WheelKeyService.kt and runs the action
/// the driver chose.
class WheelBridge {
  WheelBridge._();

  static const _ch = MethodChannel('car_launcher/wheel');
  static const _keys = EventChannel('car_launcher/wheelKeys');

  static final _presser = WheelPresser(_fire);
  static StreamSubscription<dynamic>? _sub;
  static List<String>? _sent;

  /// Set while the settings page waits for a button; it gets the next press.
  static void Function(String id, String name)? _learner;

  static void start() {
    WheelActions.start();
    NativeBridge.onHome(goToDashboard);
    listen();
  }

  /// The button part of [start].
  @visibleForTesting
  static void listen() {
    _sub ??= _keys.receiveBroadcastStream().listen(
      (e) => onKey(Map<String, dynamic>.from(e as Map)),
      onError: (_) {},
    );
    AppSettings.instance.addListener(_sendKeys);
    _sendKeys();
  }

  /// Android keeps only these keys from other apps.
  static void _sendKeys() {
    final ids = [for (final b in AppSettings.instance.wheelButtons) b.id];
    if (listEquals(ids, _sent)) return;
    _sent = ids;
    _call<void>('setKeys', {'ids': ids});
  }

  @visibleForTesting
  static void onKey(Map<String, dynamic> e) {
    final id = e['id'] as String;
    final learner = _learner;
    if (learner != null) {
      if (e['down'] == true) {
        learner(id, wheelKeyName(e['keyCode'] as int, e['scanCode'] as int));
      }
      return;
    }
    if (e['down'] != true) {
      _presser.up(id);
      return;
    }
    final b = _button(id);
    if (b != null) _presser.down(id, hasHold: b.hold != null);
  }

  static WheelButton? _button(String id) =>
      AppSettings.instance.wheelButtons.where((b) => b.id == id).firstOrNull;

  static Future<void> _fire(String id, bool hold) async {
    final b = _button(id);
    final action = hold ? b?.hold : b?.press;
    if (action == null) return;
    String? problem;
    try {
      problem = await WheelActions.run(action);
    } on PlatformException {
      problem = '${wheelActionLabel(action)} didn\'t work';
    }
    final context = appNavigator.currentContext;
    if (problem == null || context == null || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(problem, style: const TextStyle(fontSize: 18))),
      );
  }

  /// Sends the next press to [onPress] instead of running its action.
  static Future<void> learn(void Function(String id, String name) onPress) {
    _learner = onPress;
    return _call('learn', {'on': true});
  }

  static Future<void> stopLearning() {
    _learner = null;
    return _call('learn', {'on': false});
  }

  /// The accessibility permission: buttons also work over other apps.
  static Future<bool> enabled() async => await _call<bool>('enabled') ?? false;

  /// False when the unit has no such settings page.
  static Future<bool> openSettings() async =>
      await _call<bool>('openSettings') ?? false;

  static Future<T?> _call<T>(String m, [Map<String, Object?>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null;
    }
  }
}
