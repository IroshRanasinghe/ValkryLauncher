import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'drive_tracker.dart';
import 'fault_codes.dart';
import 'native_bridge.dart';
import 'sense_bridge.dart';
import 'settings.dart';

enum Door {
  fl('Front left door', 'FL'),
  fr('Front right door', 'FR'),
  rl('Rear left door', 'RL'),
  rr('Rear right door', 'RR'),
  boot('Boot', 'BT'),
  hood('Bonnet', 'HD');

  const Door(this.label, this.code);
  final String label;

  /// Short code used in the door map and by the door module.
  final String code;
}

enum LinkState { off, needsDevice, connecting, connected, error }

/// What a hybrid is doing right now, worked out from engine speed, road
/// speed, acceleration and the battery's charge.
enum EnergyFlow {
  stopped('Ready', 'Stopped, nothing running'),
  ev('EV', 'Battery is driving the wheels'),
  engine('Engine', 'Engine is driving the wheels'),
  boost('Engine + battery', 'Both are pushing for more power'),
  charging('Charging', 'Engine is charging the battery'),
  regen('Regenerating', 'Slowing down recharges the battery');

  const EnergyFlow(this.label, this.detail);
  final String label;
  final String detail;
}

/// Door status and engine data from the car, via a Bluetooth, Wi-Fi or USB OBD
/// adapter, a DIY door module, or a simulation for trying the screens out.
class CarLink extends ChangeNotifier {
  CarLink._();

  static final instance = CarLink._();

  LinkState state = LinkState.off;
  String? error;
  String? protocol;

  double? rpm, speed, coolant, load, voltage, fuel, intake;

  /// Air flow in g/s (for fuel economy).
  double? maf;

  /// Check-engine light on, and how many codes the car reports.
  bool? mil;
  int? dtcCount;

  /// Fault codes from the last "Read codes".
  List<String>? codes;
  List<String> pendingCodes = [];
  DateTime? codesReadAt;
  bool readingCodes = false;

  // Fuel economy for this trip, from OBD speed and air flow.
  double tripLiters = 0;
  double tripKm = 0;
  DateTime? _lastEconomyAt;

  /// Hybrid battery charge in percent (null when the car doesn't report it).
  double? soc;

  /// Recent charge readings, oldest first (about one every 2 s).
  final List<double> socHistory = [];

  /// Distance driven on the battery alone this trip.
  double evKm = 0;

  /// Open doors. Only meaningful while [doorsKnown].
  final Set<Door> open = {};
  bool doorsKnown = false;

  /// Headlights, on cars whose door map or module includes them ("LT").
  bool? lights;

  /// Last raw door reply, shown in settings to help set up the door map.
  String? lastDoorRaw;

  StreamSubscription<Map<String, dynamic>>? _sub;
  String? _config;
  Timer? _beepTimer;
  int _movingTicks = 0;

  bool get anyOpen => doorsKnown && open.isNotEmpty;

  bool get hasEngineData => rpm != null || coolant != null || voltage != null;

  /// Fuel flow in litres per hour (petrol: 14.7 g air per g fuel, 740 g/L).
  double? get litersPerHour => maf == null ? null : maf! * 3600 / (14.7 * 740);

  /// Hybrid running on the battery alone (engine stopped while moving).
  bool get evMode => rpm == 0 && (speed ?? 0) > 2;

  /// Instant km per litre, or null when standing still / no data.
  double? get instantKmL {
    final lph = litersPerHour, v = speed;
    if (lph == null || v == null || v < 3 || lph < 0.05) return null;
    return (v / lph).clamp(0, 99.9);
  }

  /// Average km per litre for this trip.
  double? get tripKmL => tripLiters < 0.02 ? null : tripKm / tripLiters;

  bool get overheating => (coolant ?? 0) >= 108;
  bool get coldEngine => coolant != null && coolant! < 60;

  /// 12 V battery low (below 11.8 V; a healthy one reads 12.4+ V at rest
  /// and 13.5-14.5 V while running or READY).
  bool get lowBattery => voltage != null && voltage! < 11.8;

  /// Charge going up over the last ~20 s.
  bool get socRising =>
      socHistory.length >= 10 &&
      socHistory.last - socHistory[socHistory.length - 10] > 0.3;

  EnergyFlow get energyFlow {
    final v = speed ?? _simSpeed ?? DriveTracker.instance.speedKmh;
    final r = rpm;
    final accel = _simSpeed != null
        ? (_simStep ~/ 10 == 2 ? -2.0 : 0.0)
        : DriveTracker.instance.accelKmhS;
    if (r == null) return EnergyFlow.stopped;
    if (r == 0) {
      if (v < 2) return EnergyFlow.stopped;
      return accel < -1.5 ? EnergyFlow.regen : EnergyFlow.ev;
    }
    if (v < 2) return EnergyFlow.charging;
    if (accel < -1.5) return EnergyFlow.regen;
    if ((load ?? 0) > 75 || accel > 6) return EnergyFlow.boost;
    if (socRising) return EnergyFlow.charging;
    return EnergyFlow.engine;
  }

  /// Share of this trip driven on the battery alone.
  double? get evShare => tripKm < 0.5 ? null : (evKm / tripKm).clamp(0, 1);

  void _addSoc(double v) {
    soc = v.clamp(0, 100).toDouble();
    socHistory.add(soc!);
    if (socHistory.length > 300) socHistory.removeAt(0);
  }

  void resetTrip() {
    tripLiters = 0;
    tripKm = 0;
    evKm = 0;
    _lastEconomyAt = null;
    notifyListeners();
  }

  bool get _can {
    // ATDPN answers e.g. "A6" or "6"; protocols 6-9 are CAN.
    final p = (protocol ?? '').replaceAll('A', '');
    return ['6', '7', '8', '9'].contains(p);
  }

  /// Reads stored and pending fault codes (mode 03 and 07).
  Future<void> readCodes() async {
    if (readingCodes) return;
    readingCodes = true;
    notifyListeners();
    try {
      if (AppSettings.instance.carLinkSource == CarLinkSource.simulate) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        codes = mil == true ? ['P0420'] : [];
        pendingCodes = mil == true ? ['P0171'] : [];
      } else {
        final stored = await NativeBridge.carLinkSend('03');
        final pending = await NativeBridge.carLinkSend('07');
        codes = decodeFaultCodes(stored, can: _can);
        pendingCodes = decodeFaultCodes(
          pending,
          can: _can,
          mode: 0x47,
        ).where((c) => !codes!.contains(c)).toList();
      }
      codesReadAt = DateTime.now();
    } finally {
      readingCodes = false;
      notifyListeners();
    }
  }

  /// Clears fault codes and turns the check-engine light off (mode 04).
  /// The light comes back if the fault is still there.
  Future<bool> clearCodes() async {
    if (!parked) return false;
    if (AppSettings.instance.carLinkSource == CarLinkSource.simulate) {
      mil = false;
      dtcCount = 0;
    } else {
      final r = await NativeBridge.carLinkSend('04');
      if (!r.contains('44')) return false;
      mil = false;
      dtcCount = 0;
    }
    codes = [];
    pendingCodes = [];
    notifyListeners();
    return true;
  }

  /// Simulation only: turn the check-engine light on or off.
  void toggleSimulatedMil() {
    if (AppSettings.instance.carLinkSource != CarLinkSource.simulate) return;
    mil = !(mil ?? false);
    dtcCount = mil! ? 1 : 0;
    codes = null;
    notifyListeners();
  }

  /// Moving fast enough that an open door is dangerous.
  bool get moving => (speed ?? DriveTracker.instance.speedKmh) > 5;

  /// Standing still by both the car's own speed and GPS.
  bool get parked => (speed ?? 0) < 2 && DriveTracker.instance.speedKmh < 2;

  void start() {
    _sub ??= NativeBridge.car.listen(_onEvent, onError: (Object _) {});
    AppSettings.instance.addListener(_onSettings);
    _onSettings();
  }

  void _onSettings() {
    final s = AppSettings.instance;
    final config = [
      s.carLinkSource.name,
      s.carLinkAddress,
      s.obdAdapter.name,
      s.obdUsb,
      s.obdHost,
      s.doorQuery,
      s.doorRestore,
      s.hybridQuery,
    ].join('|');
    if (config == _config) {
      // Door map may have changed: re-read the last reply with it.
      if (lastDoorRaw != null) _readDoorReply(lastDoorRaw!);
      return;
    }
    _config = config;
    restart();
  }

  /// (Re)connects using the current settings.
  Future<void> restart() async {
    final s = AppSettings.instance;
    _clear();
    try {
      await NativeBridge.carLinkDisconnect();
    } catch (_) {}
    switch (s.carLinkSource) {
      case CarLinkSource.off:
        state = LinkState.off;
      case CarLinkSource.simulate:
        state = LinkState.connected;
        protocol = 'Simulated';
        rpm = 850;
        coolant = 88;
        voltage = 14.1;
        fuel = 62;
        load = 21;
        intake = 34;
        maf = 2.4;
        mil = false;
        dtcCount = 0;
        tripKm = 12.4;
        tripLiters = 0.62;
        evKm = 4.1;
        doorsKnown = true;
        lights = false;
        socHistory.clear();
        for (var i = 0; i < 60; i++) {
          _addSoc(52 + 6 * sin(i / 9));
        }

      case CarLinkSource.obd:
      case CarLinkSource.module:
        final adapter = s.carLinkSource == CarLinkSource.obd
            ? s.obdAdapter
            : ObdAdapter.bluetooth;
        final address = switch (adapter) {
          ObdAdapter.bluetooth => s.carLinkAddress,
          ObdAdapter.wifi => 'tcp:${s.obdHost}',
          ObdAdapter.usb => s.obdUsb == null ? null : 'usb:${s.obdUsb}',
        };
        if (address == null) {
          state = LinkState.needsDevice;
          break;
        }
        state = LinkState.connecting;
        notifyListeners();
        try {
          if (adapter == ObdAdapter.usb) await Sense.usbRemember(true);
          if (adapter == ObdAdapter.bluetooth &&
              !await NativeBridge.btPermission()) {
            state = LinkState.error;
            error = 'Bluetooth permission is off';
            break;
          }
          await NativeBridge.carLinkConnect(
            address: address,
            mode: s.carLinkSource.name,
            doorQuery: _split(s.doorQuery),
            doorRestore: _split(s.doorRestore),
            hybridQuery: _split(s.hybridQuery),
          );
        } catch (e) {
          state = LinkState.error;
          error = '$e';
        }
    }
    notifyListeners();
    _updateBeeper();
  }

  /// Simulation only: open or close a door by tapping it.
  void toggleSimulated(Door d) {
    if (AppSettings.instance.carLinkSource != CarLinkSource.simulate) return;
    open.contains(d) ? open.remove(d) : open.add(d);
    notifyListeners();
    _updateBeeper();
  }

  /// Simulation only.
  void toggleSimulatedLights() {
    if (AppSettings.instance.carLinkSource != CarLinkSource.simulate) return;
    lights = !(lights ?? false);
    notifyListeners();
  }

  Timer? _simTimer;
  int _simStep = 0;

  double? _simSpeed;

  /// Simulation: while the hybrid screen is open, cycle through EV, engine,
  /// regen and charging so it can be tried out parked.
  void simulateDrive(bool on) {
    _simTimer?.cancel();
    _simTimer = null;
    _simSpeed = null;
    final sim = AppSettings.instance.carLinkSource == CarLinkSource.simulate;
    if (!on && sim) {
      rpm = 850;
      load = 21;
      // Turned off from the hybrid screen's dispose(), while the framework
      // has the widget tree locked: tell the screens underneath once it's
      // free, or their builders throw as they rebuild.
      scheduleMicrotask(notifyListeners);
    }
    if (on && sim) {
      _simTimer = Timer.periodic(const Duration(seconds: 2), (_) => _simTick());
    }
  }

  void _simTick() {
    if (AppSettings.instance.carLinkSource != CarLinkSource.simulate) {
      _simTimer?.cancel();
      _simTimer = null;
      return;
    }
    _simStep = (_simStep + 1) % 40;
    final phase = _simStep ~/ 10; // 0 EV, 1 engine, 2 regen, 3 parked charging
    rpm = phase == 0 || phase == 2 ? 0 : (phase == 1 ? 1650 : 1100);
    _simSpeed = phase == 3 ? 0 : (phase == 2 ? 30 - _simStep % 10 * 2.0 : 42);
    load = phase == 1 ? 45 : 18;
    final s = soc ?? 55;
    _addSoc(s + (phase == 0 ? -0.6 : (phase == 1 ? 0.1 : 0.5)));
    notifyListeners();
  }

  void _clear() {
    _simTimer?.cancel();
    _simTimer = null;
    _simSpeed = null;
    soc = null;
    socHistory.clear();
    error = null;
    protocol = null;
    rpm = speed = coolant = load = voltage = fuel = intake = maf = null;
    mil = null;
    dtcCount = null;
    codes = null;
    pendingCodes = [];
    open.clear();
    doorsKnown = false;
    lights = null;
    lastDoorRaw = null;
  }

  static List<String> _split(String s) => [
    for (final c in s.split(';'))
      if (c.trim().isNotEmpty) c.trim(),
  ];

  void _onEvent(Map<String, dynamic> e) {
    final source = AppSettings.instance.carLinkSource;
    if (source == CarLinkSource.simulate || source == CarLinkSource.off) {
      return; // stale event from an earlier connection
    }
    if (e['state'] case final String st) {
      switch (st) {
        case 'connecting':
          state = LinkState.connecting;
        case 'connected':
          state = LinkState.connected;
          error = null;
          protocol = e['protocol'] as String?;
        case 'error':
          state = LinkState.error;
          error = e['error'] as String?;
          doorsKnown = false;
          lights = null;
        case 'off':
          // Ignore the "off" sent while switching connections.
          break;
      }
    }
    double? n(String k) => (e[k] as num?)?.toDouble();
    if (e.containsKey('rpm')) rpm = n('rpm');
    if (e.containsKey('speed')) speed = n('speed');
    if (e.containsKey('coolant')) coolant = n('coolant');
    if (e.containsKey('load')) load = n('load');
    if (e.containsKey('voltage')) voltage = n('voltage');
    if (e.containsKey('fuel')) fuel = n('fuel');
    if (e.containsKey('intake')) intake = n('intake');
    if (e.containsKey('maf')) maf = n('maf');
    if (e['mil'] case final bool m) mil = m;
    if (e['dtcCount'] case final num c) dtcCount = c.toInt();
    if (e['soc'] case final num v) _addSoc(v.toDouble());
    if (e['hybridRaw'] case final String raw) {
      final v = decodeHybrid(
        raw,
        byte: AppSettings.instance.hybridByte,
        scale:
            hybridScales[AppSettings.instance.hybridScale.clamp(
                  0,
                  hybridScales.length - 1,
                )]
                .$2,
      );
      if (v != null) _addSoc(v);
    }
    if (e.containsKey('speed') && speed != null) {
      _addEconomy();
      if (AppSettings.instance.speedSource != SpeedSource.gps) {
        DriveTracker.instance.setObdSpeed(speed!);
      }
    }
    if (e['doorRaw'] case final String raw) {
      lastDoorRaw = raw;
      _readDoorReply(raw);
    }
    if (e['doorLine'] case final String line) {
      lastDoorRaw = line;
      _readModuleLine(line);
    }
    notifyListeners();
    _updateBeeper();
  }

  void _addEconomy() {
    final now = DateTime.now();
    final last = _lastEconomyAt;
    _lastEconomyAt = now;
    if (last == null) return;
    final dt = now.difference(last).inMilliseconds / 3600000; // hours
    if (dt <= 0 || dt > 10 / 3600) return; // skip gaps
    tripKm += (speed ?? 0) * dt;
    if (evMode) evKm += (speed ?? 0) * dt;
    tripLiters += (litersPerHour ?? 0) * dt;
  }

  /// Module lines look like "FL=1 FR=0 RL=0 RR=0 BT=0 HD=0".
  void _readModuleLine(String line) {
    final parts = RegExp(r'([A-Za-z]{2})\s*[=:]\s*([01])').allMatches(line);
    var any = false;
    for (final m in parts) {
      if (m.group(1)!.toUpperCase() == 'LT') {
        lights = m.group(2) == '1';
        continue;
      }
      final door = Door.values
          .where((d) => d.code == m.group(1)!.toUpperCase())
          .firstOrNull;
      if (door == null) continue;
      any = true;
      m.group(2) == '1' ? open.add(door) : open.remove(door);
    }
    if (any) doorsKnown = true;
  }

  /// Reads an OBD reply with the door map from settings.
  void _readDoorReply(String raw) {
    final bytes = replyBytes(raw);
    final map = parseDoorMap(AppSettings.instance.doorMap);
    final lt = parseLightBit(AppSettings.instance.doorMap);
    lights = bytes == null || lt == null || lt.byte >= bytes.length
        ? null
        : ((bytes[lt.byte] >> lt.bit) & 1 == 1) != lt.inverted;
    if (bytes == null || map.isEmpty) {
      doorsKnown = false;
      notifyListeners();
      return;
    }
    open.clear();
    var any = false;
    for (final entry in map.entries) {
      final b = entry.value;
      if (b.byte >= bytes.length) continue;
      any = true;
      final set = (bytes[b.byte] >> b.bit) & 1 == 1;
      if (set != b.inverted) open.add(entry.key);
    }
    doorsKnown = any;
    notifyListeners();
  }

  /// Charge in percent from a custom hybrid reply. [byte] counts data bytes
  /// after the echoed mode and PID (e.g. after "61 01"), so 0 is "A".
  static double? decodeHybrid(
    String raw, {
    required int byte,
    required double scale,
  }) {
    final bytes = replyBytes(raw);
    if (bytes == null || bytes.length < 2 + byte + 1) return null;
    final v = bytes[2 + byte] * scale;
    return v < 0 || v > 100 ? null : v;
  }

  /// Hex bytes of an ELM327 reply ("NO DATA" etc. give null). Multi-line
  /// replies ("0:6121..", "1:..") are joined in order.
  static List<int>? replyBytes(String raw) {
    final hex = StringBuffer();
    for (var line in raw.split('\n')) {
      line = line.trim().replaceAll(' ', '');
      line = line.replaceFirst(RegExp(r'^[0-9A-Fa-f]:'), '');
      if (RegExp(r'^[0-9A-Fa-f]+$').hasMatch(line) && line.length >= 4) {
        // A bare length line such as "012" comes before multi-frame data.
        hex.write(line);
      }
    }
    final h = hex.toString();
    if (h.isEmpty || h.length.isOdd) return null;
    return [
      for (var i = 0; i < h.length; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ];
  }

  /// The headlights' place in the door map ("LT=3.0").
  static ({int byte, int bit, bool inverted})? parseLightBit(String s) {
    final m = RegExp(
      r'\bLT\s*=\s*(!?)(\d+)\.([0-7])',
      caseSensitive: false,
    ).firstMatch(s);
    return m == null
        ? null
        : (
            byte: int.parse(m.group(2)!),
            bit: int.parse(m.group(3)!),
            inverted: m.group(1) == '!',
          );
  }

  static Map<Door, ({int byte, int bit, bool inverted})> parseDoorMap(
    String s,
  ) {
    final out = <Door, ({int byte, int bit, bool inverted})>{};
    for (final m in RegExp(
      r'([A-Za-z]{2})\s*=\s*(!?)(\d+)\.([0-7])',
    ).allMatches(s)) {
      final door = Door.values
          .where((d) => d.code == m.group(1)!.toUpperCase())
          .firstOrNull;
      if (door == null) continue;
      out[door] = (
        byte: int.parse(m.group(3)!),
        bit: int.parse(m.group(4)!),
        inverted: m.group(2) == '!',
      );
    }
    return out;
  }

  /// Beeps every few seconds while driving with a door open.
  void _updateBeeper() {
    final want = (anyOpen && AppSettings.instance.doorAlerts) || overheating;
    if (!want) {
      _beepTimer?.cancel();
      _beepTimer = null;
      return;
    }
    _beepTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      if (!moving && !overheating) {
        _movingTicks = 0;
        return;
      }
      if (_movingTicks++ % 3 == 0) {
        NativeBridge.beep().catchError((Object _) {});
      }
    });
  }
}

/// "host" or "host:port" as typed, completed with the usual port; null when
/// it can't be an address.
String? parseObdHost(String typed) {
  final m = RegExp(
    r'^([A-Za-z0-9][A-Za-z0-9.-]*)(?::(\d{1,5}))?$',
  ).firstMatch(typed.trim());
  if (m == null) return null;
  final port = int.parse(m.group(2) ?? '35000');
  return port < 1 || port > 65535 ? null : '${m.group(1)}:$port';
}
