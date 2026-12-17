import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'car_link.dart' show LinkState;
import 'drive_notices.dart';
import 'drive_tracker.dart';
import 'native_bridge.dart';
import 'sense_bridge.dart';
import 'settings.dart';
import 'tpms_codec.dart';

export 'tpms_codec.dart' show TyreReading;

enum Wheel {
  fl('Front left', 'FL'),
  fr('Front right', 'FR'),
  rl('Rear left', 'RL'),
  rr('Rear right', 'RR');

  const Wheel(this.label, this.code);
  final String label, code;

  bool get front => this == fl || this == fr;
}

enum TpmsSource {
  off('Off'),
  bluetooth('Bluetooth sensors'),
  usb('USB receiver'),
  simulate('Simulation');

  const TpmsSource(this.label);
  final String label;
}

enum PressureUnit {
  psi('psi', 6.894757, 0),
  bar('bar', 100, 1),
  kpa('kPa', 1, 0);

  const PressureUnit(this.label, this.inKpa, this.digits);
  final String label;
  final double inKpa;
  final int digits;

  /// Just the number, e.g. "32" or "2.2".
  String value(double kpa) => (kpa / inKpa).toStringAsFixed(digits);
  String format(double kpa) => '${value(kpa)} $label';
}

/// Most urgent first.
enum TyreAlert {
  losing('losing air'),
  low('low'),
  hot('very hot');

  const TyreAlert(this.label);
  final String label;
}

/// Pressure and temperature of the four tyres, from Bluetooth cap sensors or
/// a USB receiver.
class Tpms extends ChangeNotifier {
  Tpms._();

  static final instance = Tpms._();

  /// A reading older than this is shown as old and raises no alerts.
  static const staleAfter = Duration(hours: 1);

  /// Losing this much within [_lossWindow] is a leak, not a cooling tyre.
  static const _lossKpa = 20.0;
  static const _lossWindow = Duration(minutes: 10);
  static const hotAtC = 90.0;

  LinkState state = LinkState.off;
  String? error;

  /// Latest reading of every sensor heard, by sensor id.
  final Map<String, TyreReading> sensors = {};

  /// Names of Bluetooth sensors, when they send one.
  final Map<String, String> names = {};

  final Map<String, List<TyreReading>> _history = {};
  final Map<Wheel, Set<TyreAlert>> _alerts = {};
  final Map<Wheel, DateTime> _warnedAt = {};

  /// Wheel a USB receiver is learning a sensor for.
  Wheel? learning;
  Timer? _learnTimer;

  StreamSubscription<Map<String, dynamic>>? _sub;
  UsbTyreDecoder _usb = UsbTyreDecoder();
  Timer? _tick;
  Timer? _simTimer;
  String? _config;
  DateTime? _savedAt;

  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  AppSettings get _s => AppSettings.instance;
  bool get active => _s.tpmsSource != TpmsSource.off;

  // ---- Which sensor is on which wheel ----

  static String usbId(int position) =>
      'usb:${position.toRadixString(16).padLeft(2, '0')}';

  static final _fixed = {
    for (final (i, p) in UsbTyreDecoder.positions.indexed)
      usbId(p): Wheel.values[i],
    for (final w in Wheel.values) 'sim:${w.name}': w,
  };

  bool _mine(String id) => switch (_s.tpmsSource) {
    TpmsSource.off => false,
    TpmsSource.usb => id.startsWith('usb:'),
    TpmsSource.simulate => id.startsWith('sim:'),
    TpmsSource.bluetooth => !id.startsWith('usb:') && !id.startsWith('sim:'),
  };

  Map<String, Wheel> get _assigned => {
    if (_s.tpmsSource != TpmsSource.bluetooth)
      for (final e in _fixed.entries)
        if (_mine(e.key)) e.key: e.value,
    for (final e in _s.tpmsSensors.entries)
      if (_mine(e.key) && Wheel.values.asNameMap()[e.value] != null)
        e.key: Wheel.values.byName(e.value),
  };

  Wheel? wheelOf(String id) => _assigned[id];

  String? sensorOf(Wheel w) =>
      _assigned.entries.where((e) => e.value == w).firstOrNull?.key;

  /// Sensors heard that have no wheel yet, newest first.
  List<String> get unassigned {
    final a = _assigned;
    return [
      for (final id in sensors.keys)
        if (_mine(id) && !a.containsKey(id)) id,
    ]..sort((x, y) => sensors[y]!.at.compareTo(sensors[x]!.at));
  }

  /// Puts a sensor on a wheel. The wheel's old sensor takes this one's place
  /// (as when tyres are rotated), or becomes free.
  void assign(String id, Wheel to) {
    final map = {..._assigned};
    final from = map[id];
    final other = sensorOf(to);
    if (other == id) return;
    if (other != null) {
      from == null ? map.remove(other) : map[other] = from;
    }
    map[id] = to;
    _save(map);
  }

  void unassign(String id) => _save({..._assigned}..remove(id));

  void _save(Map<String, Wheel> map) {
    _s.tpmsSensors = {
      for (final e in _s.tpmsSensors.entries)
        if (!_mine(e.key)) e.key: e.value,
      for (final e in map.entries) e.key: e.value.name,
    };
    _alerts.clear();
    _warnedAt.clear();
    _evaluate();
    notifyListeners();
  }

  // ---- Readings ----

  TyreReading? reading(Wheel w) => sensors[sensorOf(w)];

  Duration age(TyreReading r) => clock().difference(r.at);
  bool fresh(TyreReading r) => age(r) < staleAfter;

  bool get hasReadings => active && Wheel.values.any((w) => reading(w) != null);

  Set<TyreAlert> alertsFor(Wheel w) => _alerts[w] ?? const {};

  /// Wheels with a problem, in order.
  List<Wheel> get troubled => [
    for (final w in Wheel.values)
      if (alertsFor(w).isNotEmpty) w,
  ];

  double lowLimit(Wheel w) => w.front ? _s.tpmsLowFront : _s.tpmsLowRear;

  void start() {
    _sub ??= Sense.tyres().listen(onEvent, onError: (Object _) {});
    _restoreLast();
    _s.addListener(_onSettings);
    _onSettings();
    // Ends a "losing air" alert and ages the readings without new data.
    _tick ??= Timer.periodic(const Duration(minutes: 1), (_) {
      if (!active) return;
      _evaluate();
      notifyListeners();
    });
  }

  void _onSettings() {
    final config = '${_s.tpmsSource.name}|${_s.tpmsUsb}';
    if (config != _config) {
      _config = config;
      restart();
    } else if (active) {
      _evaluate();
      notifyListeners();
    }
  }

  Future<void> restart() async {
    _simTimer?.cancel();
    _simTimer = null;
    _stopLearning();
    _usb = UsbTyreDecoder();
    _history.clear();
    _alerts.clear();
    _warnedAt.clear();
    error = null;
    final source = _s.tpmsSource;
    // Off until something arrives; a late answer from the old source is
    // dropped by _mine().
    state = source == TpmsSource.off ? LinkState.off : LinkState.connecting;
    await Sense.tyreStop();
    switch (source) {
      case TpmsSource.off:
        break;
      case TpmsSource.bluetooth:
        if (await Sense.tyrePermission()) {
          await Sense.tyreStart('bluetooth', null);
        } else {
          state = LinkState.error;
          error = 'Permission to hear the sensors is off';
        }
      case TpmsSource.usb:
        final device = _s.tpmsUsb;
        if (device == null) {
          state = LinkState.needsDevice;
        } else {
          await Sense.usbRemember(true);
          await Sense.tyreStart('usb', device);
        }
      case TpmsSource.simulate:
        state = LinkState.connected;
        _simKpa = {
          for (final w in Wheel.values) w: 228.0 + (w.front ? 3 : 0) + w.index,
        };
        puncture = false;
        _simulate();
        _simTimer = Timer.periodic(
          const Duration(seconds: 2),
          (_) => _simulate(),
        );
    }
    notifyListeners();
  }

  @visibleForTesting
  void onEvent(Map<String, dynamic> e) {
    final source = _s.tpmsSource;
    if (source != TpmsSource.bluetooth && source != TpmsSource.usb) return;
    if (e['state'] case final String st) {
      error = e['error'] as String?;
      state = LinkState.values.asNameMap()[st] ?? state;
    } else if (e['usb'] case final List<int> bytes) {
      if (source != TpmsSource.usb) return;
      for (final ev in _usb.add(bytes, clock())) {
        switch (ev) {
          case UsbTyreData(:final position, :final reading?):
            _add(usbId(position), reading);
          case UsbTyreData():
            break; // signal lost: the last reading simply gets old
          case UsbTyreLearnt(:final position):
            if (learning != null && wheelOf(usbId(position)) == learning) {
              _stopLearning();
            }
        }
      }
    } else if (e['data'] case final List<int> data) {
      if (source != TpmsSource.bluetooth) return;
      final r = readBleTyre(
        company: e['company'] as int,
        data: data,
        services: [for (final s in e['services'] as List) '$s'],
        at: clock(),
      );
      if (r == null) return;
      final id = e['address'] as String;
      if (e['name'] case final String n) names[id] = n;
      _add(id, r);
    } else {
      return;
    }
    _evaluate();
    notifyListeners();
  }

  void _add(String id, TyreReading r) {
    // Other cars' sensors go by all day: keep the list short.
    if (!sensors.containsKey(id) && sensors.length >= 40) {
      final old = unassigned.lastOrNull;
      if (old == null) return;
      sensors.remove(old);
      names.remove(old);
      _history.remove(old);
    }
    sensors[id] = r;
    final h = _history.putIfAbsent(id, () => []);
    h.add(r);
    h.removeWhere((x) => r.at.difference(x.at) > _lossWindow);
    final now = clock();
    if (!id.startsWith('sim:') &&
        (_savedAt == null ||
            now.difference(_savedAt!) > const Duration(minutes: 2))) {
      _savedAt = now;
      _s.tpmsLast = jsonEncode({
        for (final e in sensors.entries)
          if (wheelOf(e.key) != null) e.key: e.value.toJson(),
      });
    }
  }

  /// Shows the pressures from before until the sensors are heard again.
  void _restoreLast() {
    try {
      final m = jsonDecode(_s.tpmsLast);
      if (m is! Map) return;
      for (final e in m.entries) {
        if (TyreReading.fromJson(e.value) case final r?) {
          sensors.putIfAbsent('${e.key}', () => r);
        }
      }
    } on FormatException catch (_) {}
  }

  // ---- Alerts ----

  void _evaluate() {
    final news = <Wheel>[];
    final now = clock();
    for (final w in Wheel.values) {
      final id = sensorOf(w);
      final h = _history[id];
      h?.removeWhere((x) => now.difference(x.at) > _lossWindow);
      final r = sensors[id];
      final before = alertsFor(w);
      final after = <TyreAlert>{};
      // Only what was heard since the start: not last week's reading.
      if (r != null && fresh(r) && _history.containsKey(id)) {
        final peak = (h ?? const <TyreReading>[]).fold(
          r.kpa,
          (double m, x) => x.kpa > m ? x.kpa : m,
        );
        if (r.alarm || peak - r.kpa >= _lossKpa) after.add(TyreAlert.losing);
        // A little above the limit before it goes away, or it would flicker.
        final limit = lowLimit(w) + (before.contains(TyreAlert.low) ? 7 : 0);
        if (r.kpa < limit) after.add(TyreAlert.low);
        if ((r.tempC ?? 0) >= hotAtC) after.add(TyreAlert.hot);
      }
      _alerts[w] = after;
      if (after.isEmpty) {
        _warnedAt.remove(w);
        continue;
      }
      final last = _warnedAt[w];
      // Again every 10 minutes, but only to somebody who is still driving.
      if (after.difference(before).isNotEmpty ||
          last == null ||
          (DriveTracker.instance.speedKmh > 5 &&
              now.difference(last) >= const Duration(minutes: 10))) {
        news.add(w);
      }
    }
    if (news.isEmpty || !_s.tpmsAlerts) return;
    for (final w in news) {
      _warnedAt[w] = now;
    }
    _warn();
  }

  /// "Front left losing air · 24 psi"
  String describe(Wheel w) {
    final a = TyreAlert.values.where(alertsFor(w).contains).firstOrNull;
    final r = reading(w);
    return [
      '${w.label}${a == null ? '' : ' ${a.label}'}',
      if (r != null)
        a == TyreAlert.hot
            ? '${r.tempC!.round()}°C'
            : _s.pressureUnit.format(r.kpa),
    ].join(' · ');
  }

  void _warn() {
    final bad = troubled;
    final losing = bad.any((w) => alertsFor(w).contains(TyreAlert.losing));
    DriveNotices.instance.show(
      Notice(
        id: 'tyres',
        icon: Icons.tire_repair_rounded,
        title: bad.length == 1
            ? describe(bad.first)
            : '${bad.length} tyres need attention',
        text: bad.length == 1
            ? losing
                  ? 'Slow down gently and stop somewhere safe to check it.'
                  : alertsFor(bad.first).contains(TyreAlert.low)
                  ? 'Check it and add air soon.'
                  : 'Slow down and let it cool.'
            : bad.map(describe).join('\n'),
        color: losing ? const Color(0xFFE53935) : Colors.orange,
      ),
      duration: const Duration(seconds: 40),
    );
    NativeBridge.beep().catchError((Object _) {});
  }

  // ---- Teaching a USB receiver a new sensor ----

  Future<void> learn(Wheel w) async {
    final id = sensorOf(w);
    if (id == null || !id.startsWith('usb:')) return;
    final position = int.parse(id.substring(4), radix: 16);
    if (!await Sense.tyreSend(UsbTyreDecoder.learn(position))) return;
    learning = w;
    _learnTimer?.cancel();
    _learnTimer = Timer(const Duration(minutes: 2), cancelLearning);
    notifyListeners();
  }

  void cancelLearning() {
    if (learning == null) return;
    Sense.tyreSend(UsbTyreDecoder.stopLearning());
    _stopLearning();
    notifyListeners();
  }

  void _stopLearning() {
    _learnTimer?.cancel();
    _learnTimer = null;
    learning = null;
  }

  // ---- Simulation ----

  /// Simulation: the front left tyre is losing air.
  bool puncture = false;
  Map<Wheel, double> _simKpa = {};

  void togglePuncture() {
    puncture = !puncture;
    if (!puncture) _simKpa[Wheel.fl] = 231;
    _simulate();
  }

  void _simulate() {
    if (_s.tpmsSource != TpmsSource.simulate) return;
    if (puncture) {
      _simKpa[Wheel.fl] = (_simKpa[Wheel.fl]! - 6).clamp(60, 400);
    }
    for (final w in Wheel.values) {
      if (w == Wheel.fl && !puncture) _history.remove('sim:fl');
      _add(
        'sim:${w.name}',
        TyreReading(kpa: _simKpa[w]!, tempC: 34.0 + w.index, at: clock()),
      );
    }
    _evaluate();
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    _simTimer?.cancel();
    _tick?.cancel();
    _tick = null;
    _stopLearning();
    _s.removeListener(_onSettings);
    _sub?.cancel();
    _sub = null;
    sensors.clear();
    names.clear();
    _history.clear();
    _alerts.clear();
    _warnedAt.clear();
    _config = null;
    _savedAt = null;
    state = LinkState.off;
    error = null;
    puncture = false;
    clock = DateTime.now;
  }
}
