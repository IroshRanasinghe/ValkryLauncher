import 'package:flutter/foundation.dart';

import 'extra_bridge.dart';
import 'settings.dart';

/// Takes exact places and web-address details out of an error text before
/// it is kept, as reports leave the car when they are sent.
String scrubProblem(String s) => s
    .replaceAllMapped(
      RegExp(r'(https?://[^\s?#]+)[?#][^\s]*'),
      (m) => '${m[1]}?…',
    )
    .replaceAll(RegExp(r'-?\b\d{1,3}\.\d{4,}'), '#');

/// Notes errors in the launcher on the unit (crashes of the Android part are
/// noted by ProblemLog.kt). Nothing is sent by itself.
class ProblemLog {
  ProblemLog._();

  static void start() {
    final before = FlutterError.onError;
    FlutterError.onError = (d) {
      before?.call(d);
      // Pictures that didn't load (map without internet) aren't problems.
      if (d.silent || d.library == 'image resource service') return;
      note('Screen error', d.exceptionAsString(), d.stack);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      debugPrint('$e\n$st');
      note('Error', '$e', st);
      return true;
    };
  }

  static void note(String kind, String error, StackTrace? stack) {
    final frames = '${stack ?? ''}'.split('\n').take(12).join('\n');
    Extra.logProblem(
      kind,
      scrubProblem('$error\n$frames'.trim()),
    ).catchError((Object _) {}); // never report the report
  }

  /// The whole report as text.
  static Future<String> report(String what) async {
    final info = await Extra.deviceInfo();
    final problems = await Extra.problems();
    final unit = await Extra.unitReport().catchError((Object _) => null);
    final s = AppSettings.instance;
    return [
      'Car Launcher problem report',
      if (what.trim().isNotEmpty) '\nWhat happened:\n${what.trim()}',
      '',
      'App: ${info['app'] ?? '?'}',
      'Android: ${info['android'] ?? '?'}',
      'Unit: ${info['device'] ?? '?'}',
      'Screen: ${info['screen'] ?? '?'}',
      'Layout: ${s.layout.label}, car data: ${s.carLinkSource.label}',
      if ((info['carStarts'] ?? '').toString().isNotEmpty)
        '\nCar starts:\n${info['carStarts']}',
      if (unit != null) '\nHead unit:\n${scrubProblem(unit)}',
      '\nNoted problems: ${problems.length}',
      for (final p in problems)
        '\n${DateTime.fromMillisecondsSinceEpoch(p['time'] as int)} '
            '${p['kind']}${p['count'] == 1 ? '' : ' ×${p['count']}'}\n'
            '${p['text']}',
    ].join('\n');
  }
}
