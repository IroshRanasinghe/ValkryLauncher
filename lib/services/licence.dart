import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_nav.dart';
import 'drive_tracker.dart';
import 'licence_code.dart';
import 'more_bridge.dart';

/// How much of the free trial is used.
///
/// Head units often start with a wrong clock (1970, or the factory date)
/// until GPS or the internet sets it. Such times are never compared with
/// real ones; time the launcher runs on a wrong clock is added up instead.
class TrialClock {
  TrialClock({this.start, this.last, this.onWrongClock = Duration.zero});

  static const length = Duration(days: 7);

  /// Any earlier time is a clock that isn't set: the trial didn't exist yet.
  static final earliest = DateTime.utc(2026, 12);
  static final latest = DateTime.utc(2046);

  DateTime? start, last;
  Duration onWrongClock;

  /// [ran]: how long the launcher has been running since the last call.
  void update(DateTime now, {Duration ran = Duration.zero}) {
    final seen = last;
    final right =
        now.isAfter(earliest) &&
        now.isBefore(latest) &&
        // A day of slack for time zones and small corrections.
        (seen == null || now.isAfter(seen.subtract(const Duration(days: 1))));
    if (!right) {
      onWrongClock += ran;
      return;
    }
    start ??= now;
    if (seen == null || now.isAfter(seen)) last = now;
  }

  Duration get used =>
      (start == null ? Duration.zero : last!.difference(start!)) + onWrongClock;

  Duration get left => used >= length ? Duration.zero : length - used;
  bool get over => left == Duration.zero;

  /// Counts the day in progress: 7 on the first day, 1 on the last.
  int get daysLeft => (left.inMinutes / Duration.minutesPerDay).ceil();
}

/// The 7-day trial and the licence key of this unit.
class Licence extends ChangeNotifier {
  Licence._();

  static final instance = Licence._();

  /// Both come from tool/release.sh. The public key can only check licence
  /// keys, so it does no harm that anyone can read it in the APK.
  static const _builtInKey = String.fromEnvironment('LICENCE_PUBLIC_KEY');
  static const contact = String.fromEnvironment('LICENCE_CONTACT');

  /// Kept apart from the settings: see [prefKeys].
  static const _keyPref = '_licenceKey',
      _startPref = '_trialStart',
      _lastPref = '_trialLast',
      _wrongPref = '_trialWrongClock',
      _unitPref = '_licenceUnit';

  /// Left out of settings backups, so a backup can't restart a trial.
  static const prefKeys = {
    _keyPref,
    _startPref,
    _lastPref,
    _wrongPref,
    _unitPref,
  };

  static const _tick = Duration(minutes: 5);
  static const parkedFor = Duration(minutes: 10);

  String _publicKey = _builtInKey;
  SharedPreferences? _prefs;
  TrialClock _trial = TrialClock();
  Timer? _timer;
  DateTime Function() _now = DateTime.now;

  /// Doesn't jump when the unit's clock is set.
  final _sinceUpdate = Stopwatch(), _sinceMoving = Stopwatch();

  /// Copies made while developing have no limit. A release always has,
  /// even one built without the public key.
  bool enforced = kReleaseMode || _builtInKey.isNotEmpty;

  String unitCode = '';
  bool licensed = false;

  /// The licence screen stands in for the home screen. Never switched on
  /// while driving: see [carStarted] and [_parkedCheck].
  bool locked = false;

  int get daysLeft => _trial.daysLeft;
  bool get trialOver => _trial.over;

  /// Before runApp(), so a unit without a licence never shows the home
  /// screen first.
  Future<void> load() async {
    if (!enforced) return;
    final p = _prefs = await SharedPreferences.getInstance();
    unitCode = unitCodeFor(await _unitId(p));
    licensed = await _fits(p.getString(_keyPref) ?? '');
    DateTime? time(String k) {
      final ms = p.getInt(k);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    }

    final start = time(_startPref);
    _trial = TrialClock(
      start: start,
      last: time(_lastPref) ?? start,
      onWrongClock: Duration(milliseconds: p.getInt(_wrongPref) ?? 0),
    );
    if (licensed) return;
    await _update();
    locked = trialOver;
  }

  /// The code drivers read out, also on copies that need no licence.
  Future<String> readUnitCode() async => unitCode.isNotEmpty
      ? unitCode
      : unitCodeFor(await _unitId(await SharedPreferences.getInstance()));

  /// Keeps counting while the launcher runs.
  void start() {
    if (!enforced || licensed || _timer != null) return;
    _sinceUpdate.start();
    _sinceMoving.start();
    DriveTracker.instance.addListener(_onDrive);
    _timer = Timer.periodic(_tick, (_) => _parkedCheck());
  }

  void _onDrive() {
    if (DriveTracker.instance.speedKmh >= 3) _sinceMoving.reset();
  }

  /// Units that sleep instead of switching off get here on every start.
  Future<void> carStarted() async {
    if (!enforced || licensed) return;
    await _update();
    _lockIfOver();
  }

  Future<void> _parkedCheck() async {
    await _update();
    if (_sinceMoving.elapsed >= parkedFor) _lockIfOver();
  }

  void _lockIfOver() {
    if (locked || licensed || !trialOver) return;
    locked = true;
    // Pages left open would hide the licence screen.
    appNavigator.currentState?.popUntil((r) => r.isFirst);
    notifyListeners();
  }

  Future<void> _update() async {
    final ran = _sinceUpdate.elapsed;
    _sinceUpdate.reset();
    _trial.update(_now(), ran: ran);
    final p = _prefs!, t = _trial;
    if (t.start != null) {
      await p.setInt(_startPref, t.start!.millisecondsSinceEpoch);
      await p.setInt(_lastPref, t.last!.millisecondsSinceEpoch);
    }
    await p.setInt(_wrongPref, t.onWrongClock.inMilliseconds);
  }

  Future<bool> _fits(String key) =>
      isLicenceKey(key, unitCode: unitCode, publicKey: _publicKey);

  /// True when the key belongs to this unit; it is then kept.
  Future<bool> enter(String typed) async {
    if (!enforced || !await _fits(typed)) return false;
    await _prefs!.setString(_keyPref, cleanCode(typed));
    licensed = true;
    locked = false;
    _stop();
    notifyListeners();
    return true;
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    DriveTracker.instance.removeListener(_onDrive);
  }

  /// Android's ID for this app on this unit. It stays the same when the
  /// launcher is updated or installed again, and changes on a factory reset.
  Future<String> _unitId(SharedPreferences p) async {
    String? id;
    try {
      id = await More.unitId();
    } catch (_) {}
    if (id != null && id.isNotEmpty) return id;
    // No ID on this unit: make one up and keep it.
    var own = p.getString(_unitPref);
    if (own == null) {
      final r = Random.secure();
      own = [for (var i = 0; i < 4; i++) r.nextInt(1 << 32)].join('-');
      await p.setString(_unitPref, own);
    }
    return own;
  }

  @visibleForTesting
  void setUpForTest({
    required String publicKey,
    required DateTime Function() now,
  }) {
    _stop();
    _sinceUpdate
      ..stop()
      ..reset();
    _sinceMoving
      ..stop()
      ..reset();
    _publicKey = publicKey;
    _now = now;
    _trial = TrialClock();
    enforced = publicKey.isNotEmpty;
    licensed = locked = false;
  }
}
