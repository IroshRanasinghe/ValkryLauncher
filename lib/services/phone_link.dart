import 'dart:async';

import 'native_bridge.dart';
import 'settings.dart';

/// Apps that put CarPlay / Android Auto on a head unit's screen.
const projectionApps = <String, String>{
  'com.zjinnova.zlink': 'ZLink (CarPlay & Android Auto)',
  'cn.manstep.phonemirrorBox': 'AutoKit (Carlinkit dongle)',
  'com.carlinkit.autokit': 'AutoKit',
  'com.suding.speedplay': 'SpeedPlay',
  'gb.xxy.hr': 'Headunit Reloaded (Android Auto)',
};

final _labelHint = RegExp(
  r'carplay|car play|android auto|zlink|autokit|carlink|phone ?link|speedplay|headunit|mirror',
  caseSensitive: false,
);

/// Is [a] an app that shows CarPlay or Android Auto?
bool isProjectionApp(AppInfo a) =>
    projectionApps.containsKey(a.package) ||
    (!a.package.startsWith('builtin:') &&
        a.package != 'lk.codezync.car_launcher' &&
        _labelHint.hasMatch(a.label));

/// Opens the CarPlay / Android Auto app when the phone connects.
class PhoneLink {
  PhoneLink._();

  static DateTime? _openedAt;

  static Future<List<AppInfo>> available({bool refresh = false}) async =>
      (await NativeBridge.apps(
        refresh: refresh,
      )).where(isProjectionApp).toList();

  /// The chosen app, or the first one found.
  static Future<String?> app() async {
    final chosen = AppSettings.instance.projectionApp;
    final apps = await available();
    if (chosen != null && apps.any((a) => a.package == chosen)) return chosen;
    return apps.firstOrNull?.package;
  }

  static void start() => NativeBridge.onPhoneLink(_onLink);

  /// Makers of the serial chips in OBD cables and tyre receivers (FTDI,
  /// Silicon Labs, Prolific, WCH): plugging one in is not a phone.
  static const _serialChips = {0x0403, 0x10C4, 0x067B, 0x1A86};

  static Future<void> _onLink(Map<String, dynamic> e) async {
    if (e['kind'] == 'usb' && _serialChips.contains(e['vendor'])) return;
    if (!AppSettings.instance.autoProjection) return;
    final last = _openedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 2)) {
      return;
    }
    final pkg = await app();
    if (pkg == null) return;
    _openedAt = DateTime.now();
    // Give the phone a moment to finish connecting.
    await Future<void>.delayed(const Duration(seconds: 3));
    await NativeBridge.launch(pkg);
  }

  /// Opens the app now. False when none is installed.
  static Future<bool> open() async {
    final pkg = await app();
    if (pkg == null) return false;
    return NativeBridge.launch(pkg);
  }
}
