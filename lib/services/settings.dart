import 'dart:convert';
import 'dart:io';

import 'car_list.dart';
import 'car_wheels.dart';
import 'licence.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/car_view.dart';
import 'headlights.dart' show LightSignal;
import 'map_style.dart';
import 'native_bridge.dart';
import 'remote_catalog.dart' show offeredLayoutsKey;
import 'remote_config.dart' show RemoteConfig, RemoteValue;
import 'route_store.dart';
import 'settings_store.dart';
import 'tpms.dart' show PressureUnit, TpmsSource;
import 'welcome_voice.dart';
import 'wheel_buttons.dart';

/// followCar: dark whenever the head unit is in night mode (most units switch
/// with the headlights). Kept last so saved choices keep their numbers.
enum ThemeChoice { auto, day, night, followCar }

/// How an OBD adapter is connected.
enum ObdAdapter {
  bluetooth('Bluetooth'),
  wifi('Wi-Fi'),
  usb('USB cable');

  const ObdAdapter(this.label);
  final String label;
}

enum HomeLayout {
  classic('Classic'),
  halo('Halo'),
  calm('Calm'),
  dashboard('Dashboard'),
  sport('Sport'),
  widgets('Widgets'),
  minimal('Minimal'),
  carMap('Car beside map'),
  parked('Parked'),
  sideRail('Side rail'),
  ribbon('Ribbon'),
  appsHome('Apps home'),
  mapFirst('Map first'),
  showroom('Showroom'),
  twinDials('Twin dials'),
  glassTrio('Glass trio'),
  youtube('YouTube'),
  cockpit('Cockpit'),
  neon('Neon'),
  skyline('Skyline'),
  sideDock('Side dock');

  const HomeLayout(this.label);
  final String label;

  /// Built from the shared top bar, dock, panels and colours
  /// (cockpit_layouts.dart), filling the whole screen. The hidden layouts
  /// still have the older look.
  bool get fullScreen => switch (this) {
    classic ||
    halo ||
    dashboard ||
    minimal ||
    cockpit ||
    neon ||
    skyline ||
    sideDock => true,
    _ => false,
  };

  /// Shows a full map itself, so on a portrait screen the space below it
  /// gets music and weather instead of a second map. (Cockpit and Neon only
  /// have a faded map behind, so they get the real one below.)
  bool get hasMap => switch (this) {
    carMap || mapFirst || glassTrio => true,
    _ => false,
  };

  /// Settings for the older look have no use while no such layout is offered.
  static bool get offersOldLook => available.any((l) => !l.fullScreen);

  /// The layouts the driver can choose. The others are hidden, not removed:
  /// add one here to bring it back.
  static const available = [
    classic,
    halo,
    dashboard,
    minimal,
    cockpit,
    neon,
    skyline,
    sideDock,
  ];

  /// Lets the screenshot tests still draw the hidden layouts.
  @visibleForTesting
  static bool allowHidden = false;
}

enum AccentChoice {
  orange('Orange', Color(0xFFFF7A1A)),
  car('Match my car', null),
  blue('Blue', Color(0xFF2F7BFF)),
  cyan('Cyan', Color(0xFF00BCD4)),
  green('Green', Color(0xFF2ECC71)),
  red('Red', Color(0xFFE53935)),
  purple('Purple', Color(0xFF9C5CFF)),
  pink('Pink', Color(0xFFFF4F9A)),
  gold('Gold', Color(0xFFFFB300));

  const AccentChoice(this.label, this.color);
  final String label;
  final Color? color;
}

/// The look of the welcome screen when the car starts.
enum SplashStyle {
  headlights('Headlights'),
  ignition('Ignition'),
  showroom('Showroom');

  const SplashStyle(this.label);
  final String label;
}

enum DockStyle { appIcons, lineIcons }

/// How much the car on screen moves: braking dive, pull-away squat and road
/// bounce, as percentages of the "natural" amount.
enum Suspension {
  subtle('Subtle', 50, 50, 40),
  natural('Natural', 100, 100, 100),
  sporty('Sporty', 170, 170, 200),
  custom('Custom', 100, 100, 100);

  const Suspension(this.label, this.dive, this.squat, this.bounce);
  final String label;
  final int dive, squat, bounce;
}

/// What happens automatically when the car is started.
enum StartAction {
  none('Nothing'),
  music('Resume music'),
  nav('Open navigation'),
  radio('Play radio');

  const StartAction(this.label);
  final String label;
}

/// Where door status (and engine data) comes from.
enum CarLinkSource {
  off('Off'),
  obd('OBD adapter'),
  module('Door module'),
  simulate('Simulate');

  const CarLinkSource(this.label);
  final String label;
}

/// What a swipe on the home screen does.
/// What happens to music while the reverse camera shows.
enum ReverseMusic {
  keep('Keep playing'),
  lower('Lower it'),
  pause('Pause it');

  const ReverseMusic(this.label);
  final String label;
}

enum GestureAction {
  none('Nothing'),
  apps('All apps'),
  settings('Settings'),
  media('Music player'),
  nav('Navigation'),
  split('Split screen'),
  quick('Quick settings'),
  voice('Voice command'),
  phone('Phone'),
  camera('Reverse camera'),
  childLock('Child lock'),
  nextLayout('Next layout'),
  prevLayout('Previous layout');

  const GestureAction(this.label);
  final String label;
}

enum Swipe {
  up('Swipe up', GestureAction.apps),
  down('Swipe down', GestureAction.quick),
  left('Swipe left', GestureAction.nextLayout),
  right('Swipe right', GestureAction.prevLayout);

  const Swipe(this.label, this.defaultAction);
  final String label;
  final GestureAction defaultAction;
}

/// Which sensor drives the speed dial.
enum SpeedSource {
  auto('Auto'),
  gps('GPS'),
  obd('OBD adapter');

  const SpeedSource(this.label);
  final String label;
}

/// A service item reminded by distance driven.
class ServiceItem {
  const ServiceItem(
    this.id,
    this.label,
    this.icon,
    this.defaultKm,
    this.choices,
  );

  final String id;
  final String label;
  final IconData icon;
  final int defaultKm;
  final List<int> choices;
}

const serviceItems = <ServiceItem>[
  ServiceItem('oil', 'Engine oil', Icons.oil_barrel_outlined, 5000, [
    3000,
    5000,
    7500,
    10000,
  ]),
  ServiceItem('tyres', 'Tyre rotation', Icons.tire_repair_rounded, 10000, [
    5000,
    10000,
    15000,
  ]),
  ServiceItem('air', 'Air filter', Icons.air_rounded, 20000, [
    10000,
    20000,
    30000,
  ]),
  ServiceItem('brakes', 'Brake check', Icons.disc_full_outlined, 20000, [
    10000,
    20000,
    40000,
  ]),
];

/// Car papers with an expiry date (reminded on the home screen).
class Paper {
  const Paper(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

const papers = <Paper>[
  Paper('licence', 'Revenue licence', Icons.receipt_long_rounded),
  Paper('emission', 'Emission test', Icons.cloud_outlined),
  Paper('insurance', 'Insurance', Icons.verified_user_outlined),
  Paper('driving', 'Driving licence', Icons.badge_outlined),
];

/// Ways to turn the hybrid battery byte into a percentage.
const hybridScales = <(String, double)>[
  ('× 100 / 255', 100 / 255),
  ('÷ 2', 0.5),
  ('As is', 1),
];

class DockSlot {
  const DockSlot(
    this.id,
    this.label,
    this.icon,
    this.candidates, {
    required this.lineIcon,
  });

  final String id;
  final String label;
  final IconData icon;

  /// Outline icon used by the line-icon dock style.
  final IconData lineIcon;

  /// Package names tried in order to pick a sensible default app.
  final List<String> candidates;
}

const dockSlots = <DockSlot>[
  DockSlot('nav', 'Navigation', Icons.navigation_rounded, [
    'com.google.android.apps.maps',
    'com.waze',
    'com.sygic.aura',
    'com.here.app.maps',
  ], lineIcon: Icons.navigation_outlined),
  DockSlot('music', 'Music', Icons.music_note_rounded, [
    'com.spotify.music',
    'com.google.android.apps.youtube.music',
    'com.android.music',
    'com.android.bluetooth',
  ], lineIcon: Icons.music_note_outlined),
  DockSlot(
    'video',
    'Video',
    Icons.smart_display_rounded,
    ['com.google.android.youtube', 'com.netflix.mediaclient'],
    lineIcon: Icons.smart_display_outlined,
  ),
  DockSlot('phone', 'Phone', Icons.phone_rounded, [
    'com.google.android.dialer',
    'com.android.dialer',
    'com.android.contacts',
  ], lineIcon: Icons.phone_outlined),
  DockSlot('radio', 'Radio', Icons.radio_rounded, [
    'com.android.fmradio',
    'com.android.radio',
  ], lineIcon: Icons.radio_outlined),
  // Phone link apps on car players; falls back to Bluetooth settings.
  DockSlot(
    'connect',
    'Connectivity',
    Icons.bluetooth_connected_rounded,
    [
      'com.zjinnova.zlink',
      'cn.manstep.phonemirrorBox',
      'com.carlinkit.autokit',
      'com.suding.speedplay',
      'gb.xxy.hr',
    ],
    lineIcon: Icons.language_rounded,
  ),
  DockSlot('settings', 'Settings', Icons.settings_rounded, [
    'com.android.settings',
  ], lineIcon: Icons.settings_outlined),
];

class AppSettings extends ChangeNotifier {
  AppSettings._(SharedPreferences prefs) : _prefs = SettingsStore(prefs) {
    _prefs.onLockedWrite = RemoteConfig.tellLocked;
  }

  static late AppSettings instance;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    await _dropDrawnCar(prefs);
    instance = AppSettings._(prefs);
  }

  /// The drawn cars are gone: anyone who had one now gets the Aqua photo in
  /// the paint closest to their colour.
  static Future<void> _dropDrawnCar(SharedPreferences p) async {
    if (p.getBool('drawnCar') == true &&
        p.getString('carPhoto') == null &&
        p.getString('carImagePath') == null) {
      final c = Color(p.getInt('carColor') ?? 0xFF4FB6D8);
      double gap(Color a) =>
          (a.r - c.r) * (a.r - c.r) +
          (a.g - c.g) * (a.g - c.g) +
          (a.b - c.b) * (a.b - c.b);
      final paint = aquaPaints.reduce(
        (a, b) => gap(a.color) <= gap(b.color) ? a : b,
      );
      await p.setString('carPhoto', paint.name);
      await p.setInt('carColor', paint.color.toARGB32());
    }
    await p.remove('drawnCar');
    await p.remove('scenery'); // the built-in scenes are gone too
    await p.remove('carModel');
  }

  final SettingsStore _prefs;

  // ---- Admin website (see remote_config.dart) ----

  static const _remoteCacheKey = '_remoteCache', _remoteSentKey = '_remoteSent';

  /// The settings last received from the website. Saved quietly.
  String get remoteCache => _prefs.getString(_remoteCacheKey) ?? '';
  set remoteCache(String v) => _prefs.setString(_remoteCacheKey, v);

  /// Set by the administrator: the driver can't change it.
  bool isLocked(String key) => _prefs.isLocked(key);

  List<String>? _offered;

  /// The layouts the driver can choose: all, unless the administrator offers
  /// fewer. The one in use is always among them.
  List<HomeLayout> get layouts {
    final offered = _offered;
    if (offered == null) return HomeLayout.available;
    final saved = _prefs.getString('layout');
    return [
      for (final l in HomeLayout.available)
        if (offered.contains(l.name) || (isLocked('layout') && l.name == saved))
          l,
    ];
  }

  /// Takes over what the website says. Locked values lie over the driver's
  /// own. The others are saved as if the driver had chosen them, once for
  /// each time the administrator sends them.
  Future<void> applyRemote(Map<String, RemoteValue> values) async {
    final wasFullScreen = fullScreen;
    final offered = values[offeredLayoutsKey]?.value;
    _offered = offered is List<String> ? offered : null;

    Map<String, Object?> before;
    try {
      before = (jsonDecode(_prefs.getString(_remoteSentKey) ?? '{}') as Map)
          .cast<String, Object?>();
    } catch (_) {
      before = {};
    }
    final locked = <String, Object>{};
    final sent = <String, Object?>{};
    final saves = <Future<bool>>[];
    for (final MapEntry(key: k, value: r) in values.entries) {
      if (k == offeredLayoutsKey) continue;
      if (r.locked) {
        locked[k] = r.value;
        continue;
      }
      final mark = '${r.sentAt}:${r.value}';
      sent[k] = mark;
      if (before[k] != mark) saves.add(_save(k, r.value));
    }
    _prefs.lock(locked);
    saves.add(_prefs.own.setString(_remoteSentKey, jsonEncode(sent)));
    if (fullScreen != wasFullScreen) applyFullScreen();
    notifyListeners();
    await Future.wait(saves);
  }

  /// Saves one of the driver's own values, whatever lies over it.
  Future<bool> _save(String k, Object? v) => switch (v) {
    bool b => _prefs.own.setBool(k, b),
    int i => _prefs.own.setInt(k, i),
    double d => _prefs.own.setDouble(k, d),
    String s => _prefs.own.setString(k, s),
    List l => _prefs.own.setStringList(k, [for (final x in l) '$x']),
    _ => Future.value(false),
  };

  ThemeChoice get theme =>
      ThemeChoice.values[_prefs.getInt('theme') ?? ThemeChoice.auto.index];
  set theme(ThemeChoice v) {
    _prefs.setInt('theme', v.index);
    notifyListeners();
  }

  /// Colours of the trip map.
  MapStyle get mapStyle =>
      MapStyle.values.asNameMap()[_prefs.getString('mapStyle')] ??
      MapStyle.auto;
  set mapStyle(MapStyle v) {
    _prefs.setString('mapStyle', v.name);
    notifyListeners();
  }

  /// Classic when the saved layout is unknown or hidden, or the first one
  /// offered when Classic isn't.
  HomeLayout get layout {
    final choices = HomeLayout.allowHidden ? HomeLayout.values : layouts;
    return choices.firstWhere(
      (l) => l.name == _prefs.getString('layout'),
      orElse: () => choices.contains(HomeLayout.classic)
          ? HomeLayout.classic
          : choices.first,
    );
  }

  set layout(HomeLayout v) {
    _prefs.setString('layout', v.name);
    notifyListeners();
  }

  /// The first-run setup wizard was finished or put off.
  bool get setupSeen => _prefs.getBool('setupSeen') ?? false;
  set setupSeen(bool v) {
    _prefs.setBool('setupSeen', v);
    notifyListeners();
  }

  /// The user confirmed their car and theme in the wizard.
  bool get setupCarDone => _prefs.getBool('setupCarDone') ?? false;
  set setupCarDone(bool v) {
    _prefs.setBool('setupCarDone', v);
    notifyListeners();
  }

  /// Setup looked for a headlight signal and this head unit has none.
  bool get setupNoLightSignal => _prefs.getBool('setupNoLightSignal') ?? false;
  set setupNoLightSignal(bool v) {
    _prefs.setBool('setupNoLightSignal', v);
    notifyListeners();
  }

  /// Names of the setup steps the driver chose to skip.
  Set<String> get setupSkipped => {...?_prefs.getStringList('setupSkipped')};
  set setupSkipped(Set<String> v) {
    _prefs.setStringList('setupSkipped', v.toList());
    notifyListeners();
  }

  /// "Finish setup" pill on the home screen was closed.
  bool get setupPillHidden => _prefs.getBool('setupPillHidden') ?? false;
  set setupPillHidden(bool v) {
    _prefs.setBool('setupPillHidden', v);
    notifyListeners();
  }

  AccentChoice get accentChoice => AccentChoice.values.firstWhere(
    (a) => a.name == _prefs.getString('accent'),
    orElse: () => AccentChoice.orange,
  );

  /// False until the driver has picked an accent colour.
  bool get accentChosen => _prefs.containsKey('accent');
  set accentChoice(AccentChoice v) {
    _prefs.setString('accent', v.name);
    notifyListeners();
  }

  /// The accent colour in use ("Match my car" follows the car's paint).
  Color get accentColor => accentChoice.color ?? carColor;

  /// Dial turns green / accent / red with steady / rising / hard acceleration.
  bool get speedColors => _prefs.getBool('speedColors') ?? true;
  set speedColors(bool v) {
    _prefs.setBool('speedColors', v);
    notifyListeners();
  }

  DockStyle get dockStyle => DockStyle.values.firstWhere(
    (d) => d.name == _prefs.getString('dockStyle'),
    orElse: () => DockStyle.lineIcons,
  );
  set dockStyle(DockStyle v) {
    _prefs.setString('dockStyle', v.name);
    notifyListeners();
  }

  /// Segmented speed dial (default) instead of a smooth arc.
  bool get segmentedDial => _prefs.getBool('segmentedDial') ?? true;
  set segmentedDial(bool v) {
    _prefs.setBool('segmentedDial', v);
    notifyListeners();
  }

  /// Plain flat panels (default) instead of glassy cards.
  bool get flatCards => _prefs.getBool('flatCards') ?? true;
  set flatCards(bool v) {
    _prefs.setBool('flatCards', v);
    notifyListeners();
  }

  /// Show coolant / battery / km/L chips over the car. Warnings (check
  /// engine, service due, overheating) always show.
  bool get homeCarData => _prefs.getBool('homeCarData') ?? false;
  set homeCarData(bool v) {
    _prefs.setBool('homeCarData', v);
    notifyListeners();
  }

  StartAction get startAction => StartAction.values.firstWhere(
    (a) => a.name == _prefs.getString('startAction'),
    orElse: () => StartAction.none,
  );
  set startAction(StartAction v) {
    _prefs.setString('startAction', v.name);
    notifyListeners();
  }

  // Each car-start step has its own switch. Until the driver sets one, it
  // follows the single choice older versions had ([startAction]).

  /// Carry on with the music when the car starts. Off when the radio is on.
  bool get startMusic =>
      _prefs.getBool('startMusic') ?? startAction == StartAction.music;
  set startMusic(bool v) {
    _prefs.setBool('startMusic', v);
    if (v) _prefs.setBool('startRadio', false);
    notifyListeners();
  }

  /// Play the radio when the car starts. Off when the music is on.
  bool get startRadio =>
      _prefs.getBool('startRadio') ?? startAction == StartAction.radio;
  set startRadio(bool v) {
    _prefs.setBool('startRadio', v);
    if (v) _prefs.setBool('startMusic', false);
    notifyListeners();
  }

  /// Open the navigation app when the car starts.
  bool get startNav =>
      _prefs.getBool('startNav') ?? startAction == StartAction.nav;
  set startNav(bool v) {
    _prefs.setBool('startNav', v);
    notifyListeners();
  }

  /// Come back to the launcher once every step has run.
  bool get startEndHome => _prefs.getBool('startEndHome') ?? false;
  set startEndHome(bool v) {
    _prefs.setBool('startEndHome', v);
    notifyListeners();
  }

  /// The app that played music last, for "Resume music". Saved quietly.
  String? get lastPlayer => _prefs.getString('lastPlayer');
  set lastPlayer(String v) => _prefs.setString('lastPlayer', v);

  /// Reset the trip counter on every car start.
  bool get resetTripOnStart => _prefs.getBool('resetTripOnStart') ?? true;
  set resetTripOnStart(bool v) {
    _prefs.setBool('resetTripOnStart', v);
    notifyListeners();
  }

  /// See [Playlists].
  String get playlistsJson => _prefs.getString('playlists') ?? '[]';
  set playlistsJson(String v) {
    _prefs.setString('playlists', v);
    notifyListeners();
  }

  /// Four digits asked for to switch the child lock off; empty = hold only.
  String get childPin => _prefs.getString('childPin') ?? '';
  set childPin(String v) {
    _prefs.setString('childPin', v);
    notifyListeners();
  }

  /// The OBD adapter is a Wi-Fi hotspot rather than Bluetooth.
  // "obdWifi" was the choice before USB adapters were added.
  ObdAdapter get obdAdapter =>
      ObdAdapter.values.asNameMap()[_prefs.getString('obdAdapter')] ??
      (_prefs.getBool('obdWifi') == true
          ? ObdAdapter.wifi
          : ObdAdapter.bluetooth);
  set obdAdapter(ObdAdapter v) {
    _prefs.setString('obdAdapter', v.name);
    notifyListeners();
  }

  /// USB adapter ("vid:pid") and its name.
  String? get obdUsb => _prefs.getString('obdUsb');
  String? get obdUsbName => _prefs.getString('obdUsbName');
  void setObdUsb(String address, String name) {
    _prefs.setString('obdUsb', address);
    _prefs.setString('obdUsbName', name);
    notifyListeners();
  }

  // ---- Tyre pressure ----

  TpmsSource get tpmsSource =>
      TpmsSource.values.asNameMap()[_prefs.getString('tpmsSource')] ??
      TpmsSource.off;
  set tpmsSource(TpmsSource v) {
    _prefs.setString('tpmsSource', v.name);
    notifyListeners();
  }

  /// USB receiver ("vid:pid") and its name.
  String? get tpmsUsb => _prefs.getString('tpmsUsb');
  String? get tpmsUsbName => _prefs.getString('tpmsUsbName');
  void setTpmsUsb(String address, String name) {
    _prefs.setString('tpmsUsb', address);
    _prefs.setString('tpmsUsbName', name);
    notifyListeners();
  }

  /// Wheel name by sensor id.
  Map<String, String> get tpmsSensors {
    try {
      return (jsonDecode(_prefs.getString('tpmsSensors') ?? '{}') as Map)
          .cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  set tpmsSensors(Map<String, String> v) {
    _prefs.setString('tpmsSensors', jsonEncode(v));
    notifyListeners();
  }

  PressureUnit get pressureUnit =>
      PressureUnit.values.asNameMap()[_prefs.getString('pressureUnit')] ??
      PressureUnit.psi;
  set pressureUnit(PressureUnit v) {
    _prefs.setString('pressureUnit', v.name);
    notifyListeners();
  }

  /// Warn below this, in kPa (180 kPa = 26 psi).
  static const defaultLowKpa = 180.0;
  double get tpmsLowFront => _prefs.getDouble('tpmsLowFront') ?? defaultLowKpa;
  set tpmsLowFront(double v) {
    _prefs.setDouble('tpmsLowFront', v);
    notifyListeners();
  }

  double get tpmsLowRear => _prefs.getDouble('tpmsLowRear') ?? defaultLowKpa;
  set tpmsLowRear(double v) {
    _prefs.setDouble('tpmsLowRear', v);
    notifyListeners();
  }

  bool get tpmsAlerts => _prefs.getBool('tpmsAlerts') ?? true;
  set tpmsAlerts(bool v) {
    _prefs.setBool('tpmsAlerts', v);
    notifyListeners();
  }

  /// All four pressures on the home screen (a warning always shows).
  bool get tpmsHome => _prefs.getBool('tpmsHome') ?? true;
  set tpmsHome(bool v) {
    _prefs.setBool('tpmsHome', v);
    notifyListeners();
  }

  /// Last readings, shown until the sensors are heard again. Saved often, so
  /// it doesn't notify.
  String get tpmsLast => _prefs.getString('tpmsLast') ?? '{}';
  set tpmsLast(String v) => _prefs.setString('tpmsLast', v);

  // ---- Headlights ----

  /// The head unit's value that follows the headlights, once learnt.
  LightSignal? get lightSignal {
    final v = _prefs.getStringList('lightSignal');
    return v == null || v.length != 3 ? null : (key: v[0], on: v[1], off: v[2]);
  }

  set lightSignal(LightSignal? v) {
    v == null
        ? _prefs.remove('lightSignal')
        : _prefs.setStringList('lightSignal', [v.key, v.on, v.off]);
    notifyListeners();
  }

  /// Where a Wi-Fi adapter listens; nearly all of them use this one.
  static const defaultObdHost = '192.168.0.10:35000';
  String get obdHost => _prefs.getString('obdHost') ?? defaultObdHost;
  set obdHost(String v) {
    _prefs.setString('obdHost', v);
    notifyListeners();
  }

  /// Speeds and distances in mph and miles instead of km/h and km.
  bool get miles => _prefs.getBool('miles') ?? false;
  set miles(bool v) {
    _prefs.setBool('miles', v);
    notifyListeners();
  }

  // ---- Car link ----

  CarLinkSource get carLinkSource => CarLinkSource.values.firstWhere(
    (c) => c.name == _prefs.getString('carLinkSource'),
    orElse: () => CarLinkSource.off,
  );
  set carLinkSource(CarLinkSource v) {
    _prefs.setString('carLinkSource', v.name);
    notifyListeners();
  }

  /// Paired Bluetooth device used for the car link.
  String? get carLinkAddress => _prefs.getString('carLinkAddress');
  String? get carLinkName => _prefs.getString('carLinkName');
  void setCarLinkDevice(String address, String name) {
    _prefs.setString('carLinkAddress', address);
    _prefs.setString('carLinkName', name);
    notifyListeners();
  }

  /// OBD commands that ask the car for door status, separated by ";".
  /// The reply to the last one is read with [doorMap].
  String get doorQuery => _prefs.getString('doorQuery') ?? '';
  set doorQuery(String v) {
    _prefs.setString('doorQuery', v.trim());
    notifyListeners();
  }

  /// Commands sent after the door query to go back to normal engine data.
  String get doorRestore =>
      _prefs.getString('doorRestore') ?? 'ATSH7DF;ATCRA;ATCEA';
  set doorRestore(String v) {
    _prefs.setString('doorRestore', v.trim());
    notifyListeners();
  }

  /// Which bit of the door reply means which door is open, e.g.
  /// "FL=3.5 FR=3.4 RL=3.3 RR=3.2 BT=3.1" (byte.bit, bytes counted from 0).
  /// Add "!" to a door when the bit is 0 for open, e.g. "FL=!3.5".
  String get doorMap => _prefs.getString('doorMap') ?? '';
  set doorMap(String v) {
    _prefs.setString('doorMap', v.trim());
    notifyListeners();
  }

  /// Banner on the home screen while a door is open.
  bool get doorAlerts => _prefs.getBool('doorAlerts') ?? true;
  set doorAlerts(bool v) {
    _prefs.setBool('doorAlerts', v);
    notifyListeners();
  }

  SpeedSource get speedSource => SpeedSource.values.firstWhere(
    (v) => v.name == _prefs.getString('speedSource'),
    orElse: () => SpeedSource.auto,
  );
  set speedSource(SpeedSource v) {
    _prefs.setString('speedSource', v.name);
    notifyListeners();
  }

  // ---- Odometer and service reminders ----

  /// The car's odometer as the app knows it (set by the user, then counted
  /// up with GPS). Null until the user enters a reading.
  double? get odometerKm => _prefs.getDouble('odometerKm');

  /// Sets the reading; items never serviced count from here.
  void setOdometer(double km) {
    _prefs.setDouble('odometerKm', km);
    for (final item in serviceItems) {
      if (_prefs.getDouble('svc_${item.id}_done') == null) {
        _prefs.setDouble('svc_${item.id}_done', km);
      }
    }
    notifyListeners();
  }

  /// Adds driven distance. Saved quietly (no rebuild for every metre).
  void addOdometer(double km) {
    final o = odometerKm;
    if (o == null || km <= 0) return;
    _prefs.setDouble('odometerKm', o + km);
  }

  int serviceInterval(ServiceItem i) =>
      _prefs.getInt('svc_${i.id}_every') ?? i.defaultKm;
  void setServiceInterval(ServiceItem i, int km) {
    _prefs.setInt('svc_${i.id}_every', km);
    notifyListeners();
  }

  double? serviceDoneAt(ServiceItem i) => _prefs.getDouble('svc_${i.id}_done');
  void markServiced(ServiceItem i) {
    final o = odometerKm;
    if (o == null) return;
    _prefs.setDouble('svc_${i.id}_done', o);
    notifyListeners();
  }

  /// Km left until [i] is due (negative when overdue), or null.
  double? serviceLeftKm(ServiceItem i) {
    final o = odometerKm, done = serviceDoneAt(i);
    if (o == null || done == null) return null;
    return done + serviceInterval(i) - o;
  }

  /// Items due within 500 km or overdue, most urgent first.
  List<ServiceItem> get serviceDue {
    final due = [
      for (final i in serviceItems)
        if ((serviceLeftKm(i) ?? double.infinity) <= 500) i,
    ];
    due.sort((a, b) => serviceLeftKm(a)!.compareTo(serviceLeftKm(b)!));
    return due;
  }

  // ---- Widgets, wallpaper, gestures ----

  /// Android widget ids placed on the Widgets layout (up to 4).
  List<int> get widgetIds => [
    for (final v in _prefs.getStringList('widgetIds') ?? const <String>[])
      if (int.tryParse(v) != null) int.parse(v),
  ];
  set widgetIds(List<int> v) {
    _prefs.setStringList('widgetIds', [for (final i in v) '$i']);
    notifyListeners();
  }

  String? get wallpaperPath => _prefs.getString('wallpaperPath');
  set wallpaperPath(String? v) {
    v == null
        ? _prefs.remove('wallpaperPath')
        : _prefs.setString('wallpaperPath', v);
    notifyListeners();
  }

  /// How much the wallpaper is darkened (0-0.8) so cards stay readable.
  double get wallpaperDim => _prefs.getDouble('wallpaperDim') ?? 0.45;
  set wallpaperDim(double v) {
    _prefs.setDouble('wallpaperDim', v);
    notifyListeners();
  }

  GestureAction gesture(Swipe s) => GestureAction.values.firstWhere(
    (a) => a.name == _prefs.getString('swipe_${s.name}'),
    orElse: () => s.defaultAction,
  );
  void setGesture(Swipe s, GestureAction a) {
    _prefs.setString('swipe_${s.name}', a.name);
    notifyListeners();
  }

  // ---- Backup ----

  /// Every setting as JSON (for backup files).
  /// [routes] are the drives' routes, which are kept outside the settings.
  String exportJson({Map<String, String> routes = const {}}) {
    final out = <String, Object?>{
      '_app': 'car_launcher',
      '_version': 1,
      if (routes.isNotEmpty) '_routes': routes,
    };
    for (final k in _prefs.own.getKeys()) {
      // Device-only.
      if (const {
        'wallpaperPath',
        'widgetIds',
        'fuelQrPath',
        'childPin',
        'tpmsLast',
        'lightSignal',
        'setupNoLightSignal',
        'setupSkipped',
        _remoteCacheKey,
        _remoteSentKey,
        ...Licence.prefKeys,
      }.contains(k)) {
        continue;
      }
      out[k] = _prefs.own.get(k);
    }
    return const JsonEncoder.withIndent('  ').convert(out);
  }

  /// Restores a backup. Returns false if the file isn't a backup.
  Future<bool> importJson(String text) async {
    final Object? data;
    try {
      data = jsonDecode(text);
    } catch (_) {
      return false;
    }
    if (data is! Map || data['_app'] != 'car_launcher') return false;
    await RouteStore.import(data['_routes']);
    for (final e in data.entries) {
      final k = e.key as String, v = e.value;
      if (k.startsWith('_')) continue;
      await _save(k, v);
    }
    notifyListeners();
    return true;
  }

  // ---- Floating speed, split screen, screensaver ----

  /// Speed bubble on top of other apps.
  bool get floatingSpeed => _prefs.getBool('floatingSpeed') ?? false;
  set floatingSpeed(bool v) {
    _prefs.setBool('floatingSpeed', v);
    notifyListeners();
  }

  /// Bubble size in dp.
  int get floatingSize => _prefs.getInt('floatingSize') ?? 96;
  set floatingSize(int v) {
    _prefs.setInt('floatingSize', v);
    notifyListeners();
  }

  /// Apps for the split-screen button (null = navigation / music dock apps).
  String? get splitLeft => _prefs.getString('splitLeft') ?? dockApp('nav');
  String? get splitRight => _prefs.getString('splitRight') ?? dockApp('music');
  void setSplit({String? left, String? right}) {
    if (left != null) _prefs.setString('splitLeft', left);
    if (right != null) _prefs.setString('splitRight', right);
    notifyListeners();
  }

  /// Minutes without a touch (while parked) before the clock screensaver;
  /// 0 = off.
  int get screensaverMinutes => _prefs.getInt('screensaverMinutes') ?? 0;
  set screensaverMinutes(int v) {
    _prefs.setInt('screensaverMinutes', v);
    notifyListeners();
  }

  // ---- Brightness and car-start apps ----

  /// Sets the screen brightness at sunrise / sunset.
  bool get autoBrightness => _prefs.getBool('autoBrightness') ?? false;
  set autoBrightness(bool v) {
    _prefs.setBool('autoBrightness', v);
    notifyListeners();
  }

  /// Percent (5-100).
  int get dayBrightness => _prefs.getInt('dayBrightness') ?? 100;
  set dayBrightness(int v) {
    _prefs.setInt('dayBrightness', v);
    notifyListeners();
  }

  int get nightBrightness => _prefs.getInt('nightBrightness') ?? 35;
  set nightBrightness(int v) {
    _prefs.setInt('nightBrightness', v);
    notifyListeners();
  }

  /// Apps opened one after another when the car starts (dashcam, OBD...).
  List<String> get startApps => _prefs.getStringList('startApps') ?? const [];
  set startApps(List<String> v) {
    _prefs.setStringList('startApps', v);
    notifyListeners();
  }

  /// Return to the home screen after opening the start apps.
  bool get startReturnHome => _prefs.getBool('startReturnHome') ?? true;
  set startReturnHome(bool v) {
    _prefs.setBool('startReturnHome', v);
    notifyListeners();
  }

  // ---- Messages ----

  /// Pop-up on the home screen for WhatsApp / SMS / Telegram messages.
  bool get messagePopups => _prefs.getBool('messagePopups') ?? true;
  set messagePopups(bool v) {
    _prefs.setBool('messagePopups', v);
    notifyListeners();
  }

  /// Read messages aloud: 0 off, 1 sender only, 2 sender and message.
  int get messageRead => _prefs.getInt('messageRead') ?? 0;
  set messageRead(int v) {
    _prefs.setInt('messageRead', v);
    notifyListeners();
  }

  // ---- Sound ----

  /// Volume goes up with speed: 0 off, 1 gentle, 2 normal, 3 strong.
  int get speedVolume => _prefs.getInt('speedVolume') ?? 0;
  set speedVolume(int v) {
    _prefs.setInt('speedVolume', v);
    notifyListeners();
  }

  /// Saved internet radio stations as {name, url, favicon, country}.
  List<Map<String, String>> get radioFavourites {
    final raw = _prefs.getString('radioFavourites');
    if (raw == null) return [];
    return [
      for (final m in jsonDecode(raw) as List)
        Map<String, String>.from(m as Map),
    ];
  }

  set radioFavourites(List<Map<String, String>> v) {
    _prefs.setString('radioFavourites', jsonEncode(v));
    notifyListeners();
  }

  /// The internet radio station played last, for "Play the radio" when the
  /// car starts. Saved quietly.
  Map<String, String>? get radioLast {
    final raw = _prefs.getString('radioLast');
    if (raw == null) return null;
    try {
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  set radioLast(Map<String, String>? v) => v == null
      ? _prefs.remove('radioLast')
      : _prefs.setString('radioLast', jsonEncode(v));

  /// Steering wheel buttons the driver gave an action. Damaged data counts as
  /// none, so it can never stop the launcher from starting.
  List<WheelButton> get wheelButtons {
    final raw = _prefs.getString('wheelButtons');
    if (raw == null) return [];
    try {
      return [
        for (final m in jsonDecode(raw) as List) WheelButton.fromMap(m as Map),
      ];
    } catch (_) {
      return [];
    }
  }

  set wheelButtons(List<WheelButton> v) {
    _prefs.setString(
      'wheelButtons',
      jsonEncode([for (final b in v) b.toMap()]),
    );
    notifyListeners();
  }

  /// 0 means off.
  int get speedLimit => _prefs.getInt('speedLimit') ?? 0;
  set speedLimit(int v) {
    _prefs.setInt('speedLimit', v);
    notifyListeners();
  }

  // ---- Reverse camera ----

  /// Camera names from the camera plugin; null = first back-facing one.
  String? get rearCamera => _prefs.getString('rearCamera');
  set rearCamera(String? v) {
    v == null ? _prefs.remove('rearCamera') : _prefs.setString('rearCamera', v);
    notifyListeners();
  }

  /// Second camera (front / dashcam); null = none.
  String? get frontCamera => _prefs.getString('frontCamera');
  set frontCamera(String? v) {
    v == null
        ? _prefs.remove('frontCamera')
        : _prefs.setString('frontCamera', v);
    notifyListeners();
  }

  /// The unit's own camera app, opened when no camera is visible to apps.
  String? get cameraApp => _prefs.getString('cameraApp');
  set cameraApp(String? v) {
    v == null ? _prefs.remove('cameraApp') : _prefs.setString('cameraApp', v);
    notifyListeners();
  }

  /// Open the camera when reversing is detected.
  bool get autoCamera => _prefs.getBool('autoCamera') ?? true;
  set autoCamera(bool v) {
    _prefs.setBool('autoCamera', v);
    notifyListeners();
  }

  /// Seconds the camera stays after reversing ends.
  int get cameraHoldSec => _prefs.getInt('cameraHoldSec') ?? 5;
  set cameraHoldSec(int v) {
    _prefs.setInt('cameraHoldSec', v);
    notifyListeners();
  }

  bool get guideLines => _prefs.getBool('guideLines') ?? true;
  set guideLines(bool v) {
    _prefs.setBool('guideLines', v);
    notifyListeners();
  }

  /// Guide lines bend with the turn.
  bool get bendingLines => _prefs.getBool('bendingLines') ?? true;
  set bendingLines(bool v) {
    _prefs.setBool('bendingLines', v);
    notifyListeners();
  }

  /// Mirror the picture (most reversing cameras already send it mirrored).
  bool get cameraMirror => _prefs.getBool('cameraMirror') ?? false;
  set cameraMirror(bool v) {
    _prefs.setBool('cameraMirror', v);
    notifyListeners();
  }

  bool get reverseBeeps => _prefs.getBool('reverseBeeps') ?? true;
  set reverseBeeps(bool v) {
    _prefs.setBool('reverseBeeps', v);
    notifyListeners();
  }

  ReverseMusic get reverseMusic =>
      ReverseMusic.values.asNameMap()[_prefs.getString('reverseMusic')] ??
      ReverseMusic.lower;
  set reverseMusic(ReverseMusic v) {
    _prefs.setString('reverseMusic', v.name);
    notifyListeners();
  }

  /// Sign of the forward acceleration on this unit's screen axis, learnt
  /// from normal driving (0 = not learnt yet).
  int get forwardAxisSign => _prefs.getInt('forwardAxisSign') ?? 0;
  set forwardAxisSign(int v) => _prefs.setInt('forwardAxisSign', v);

  Color get carColor => Color(_prefs.getInt('carColor') ?? 0xFF4FB6D8);
  set carColor(Color v) {
    _prefs.setInt('carColor', v.toARGB32());
    notifyListeners();
  }

  /// Apps hidden from the app list (still found by search).
  Set<String> get hiddenApps =>
      (_prefs.getStringList('hiddenApps') ?? const []).toSet();
  void setAppHidden(String package, bool hidden) {
    final h = hiddenApps;
    hidden ? h.add(package) : h.remove(package);
    _prefs.setStringList('hiddenApps', h.toList());
    notifyListeners();
  }

  String? dockApp(String slotId) => _prefs.getString('dock_$slotId');

  void setDockApp(String slotId, String? package) {
    if (package == null) {
      _prefs.remove('dock_$slotId');
    } else {
      _prefs.setString('dock_$slotId', package);
    }
    _prefs.setBool('dock_${slotId}_set', true);
    notifyListeners();
  }

  Future<void> resetDockSlot(String slotId) async {
    await _prefs.remove('dock_$slotId');
    await _prefs.remove('dock_${slotId}_set');
  }

  // ---- Stored lists (trips, refuels...) as JSON ----------------------------

  String? raw(String key) => _prefs.getString(key);
  void setRaw(String key, String value, {bool notify = true}) {
    _prefs.setString(key, value);
    if (notify) notifyListeners();
  }

  // ---- Places ---------------------------------------------------------------

  String get homeAddress => _prefs.getString('homeAddress') ?? '';
  set homeAddress(String v) {
    _prefs.setString('homeAddress', v.trim());
    notifyListeners();
  }

  String get workAddress => _prefs.getString('workAddress') ?? '';
  set workAddress(String v) {
    _prefs.setString('workAddress', v.trim());
    notifyListeners();
  }

  // ---- Road speed limits ----------------------------------------------------

  /// Look up the road's limit on OpenStreetMap.
  bool get roadLimits => _prefs.getBool('roadLimits') ?? true;
  set roadLimits(bool v) {
    _prefs.setBool('roadLimits', v);
    notifyListeners();
  }

  /// km/h over the limit allowed before the warning beeps.
  int get limitMargin => _prefs.getInt('limitMargin') ?? 5;
  set limitMargin(int v) {
    _prefs.setInt('limitMargin', v);
    notifyListeners();
  }

  /// What the car's own meter shows when GPS says 50 (50 = no change).
  int get meterAt50 => (_prefs.getInt('meterAt50') ?? 50).clamp(50, 60);
  set meterAt50(int v) {
    _prefs.setInt('meterAt50', v);
    notifyListeners();
  }

  double get meterFactor => meterAt50 / 50;

  // ---- Car papers -----------------------------------------------------------

  DateTime? paperDate(Paper p) {
    final ms = _prefs.getInt('paper_${p.id}');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  void setPaperDate(Paper p, DateTime? d) {
    d == null
        ? _prefs.remove('paper_${p.id}')
        : _prefs.setInt('paper_${p.id}', d.millisecondsSinceEpoch);
    notifyListeners();
  }

  /// Days until [p] expires (negative = expired), or null when not set.
  int? paperDaysLeft(Paper p, [DateTime? now]) {
    final d = paperDate(p);
    if (d == null) return null;
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    return DateUtils.dateOnly(d).difference(today).inDays;
  }

  /// How many days before expiry to start reminding.
  int get paperWarnDays => _prefs.getInt('paperWarnDays') ?? 30;
  set paperWarnDays(int v) {
    _prefs.setInt('paperWarnDays', v);
    notifyListeners();
  }

  /// Papers expiring soon or expired, soonest first.
  List<Paper> papersDue([DateTime? now]) {
    final due = [
      for (final p in papers)
        if ((paperDaysLeft(p, now) ?? 9999) <= paperWarnDays) p,
    ];
    due.sort(
      (a, b) => paperDaysLeft(a, now)!.compareTo(paperDaysLeft(b, now)!),
    );
    return due;
  }

  // ---- Phone ----------------------------------------------------------------

  List<Map<String, String>> get phoneFavourites {
    final raw = _prefs.getString('phoneFavourites');
    if (raw == null) return const [];
    try {
      return [
        for (final m in jsonDecode(raw) as List)
          Map<String, String>.from(m as Map),
      ];
    } catch (_) {
      return const [];
    }
  }

  set phoneFavourites(List<Map<String, String>> v) {
    _prefs.setString('phoneFavourites', jsonEncode(v));
    notifyListeners();
  }

  // ---- Hybrid battery -------------------------------------------------------

  /// Custom OBD commands for the hybrid battery, separated by ";". Empty
  /// uses the standard PID 015B.
  String get hybridQuery => _prefs.getString('hybridQuery') ?? '';
  set hybridQuery(String v) {
    _prefs.setString('hybridQuery', v.trim());
    notifyListeners();
  }

  /// Which reply byte holds the charge (0 = first data byte, "A").
  int get hybridByte => _prefs.getInt('hybridByte') ?? 0;
  set hybridByte(int v) {
    _prefs.setInt('hybridByte', v);
    notifyListeners();
  }

  int get hybridScale => _prefs.getInt('hybridScale') ?? 0;
  set hybridScale(int v) {
    _prefs.setInt('hybridScale', v);
    notifyListeners();
  }

  /// Picture of the driver's fuel QR code, or null.
  String? get fuelQrPath => _prefs.getString('fuelQrPath');
  set fuelQrPath(String? v) {
    v == null ? _prefs.remove('fuelQrPath') : _prefs.setString('fuelQrPath', v);
    notifyListeners();
  }

  // ---- Fuel range ----------------------------------------------------------

  /// Fuel tank size in litres (Aqua: 36 L).
  int get tankLiters => _prefs.getInt('tankLiters') ?? 36;
  set tankLiters(int v) {
    _prefs.setInt('tankLiters', v);
    notifyListeners();
  }

  /// Warn when the range drops below this (0 = off).
  int get lowFuelKm => _prefs.getInt('lowFuelKm') ?? 50;
  set lowFuelKm(int v) {
    _prefs.setInt('lowFuelKm', v);
    notifyListeners();
  }

  // ---- Driving reminders ----------------------------------------------------

  /// Suggest a break after this many hours of driving (0 = off).
  double get breakHours => _prefs.getDouble('breakHours') ?? 2;
  set breakHours(double v) {
    _prefs.setDouble('breakHours', v);
    notifyListeners();
  }

  bool get lightsReminder => _prefs.getBool('lightsReminder') ?? true;
  set lightsReminder(bool v) {
    _prefs.setBool('lightsReminder', v);
    notifyListeners();
  }

  /// Show the score and a tip after each drive.
  bool get driveScoreTips => _prefs.getBool('driveScoreTips') ?? true;
  set driveScoreTips(bool v) {
    _prefs.setBool('driveScoreTips', v);
    notifyListeners();
  }

  // ---- Phone link (CarPlay / Android Auto apps) ------------------------------

  String? get projectionApp => _prefs.getString('projectionApp');
  set projectionApp(String? v) {
    v == null
        ? _prefs.remove('projectionApp')
        : _prefs.setString('projectionApp', v);
    notifyListeners();
  }

  /// Open the phone-link app when a phone connects.
  bool get autoProjection => _prefs.getBool('autoProjection') ?? true;
  set autoProjection(bool v) {
    _prefs.setBool('autoProjection', v);
    notifyListeners();
  }

  // ---- Car and driver -------------------------------------------------------

  String get carBrand => _prefs.getString('carBrand') ?? '';
  set carBrand(String v) {
    _prefs.setString('carBrand', v.trim());
    notifyListeners();
  }

  String get carModelName => _prefs.getString('carModelName') ?? '';
  set carModelName(String v) {
    _prefs.setString('carModelName', v.trim());
    notifyListeners();
  }

  /// e.g. "2015" (empty when not set).
  String get carYear => _prefs.getString('carYear') ?? '';
  set carYear(String v) {
    _prefs.setString('carYear', v.trim());
    notifyListeners();
  }

  /// As typed, e.g. "1500 cc" or "1.5 L" (empty when not set).
  String get engineSize => _prefs.getString('engineSize') ?? '';
  set engineSize(String v) {
    _prefs.setString('engineSize', v.trim());
    notifyListeners();
  }

  /// Number plate, e.g. "CAB-1234" (empty when not set).
  String get carPlate => _prefs.getString('carPlate') ?? '';
  set carPlate(String v) {
    _prefs.setString('carPlate', v.trim().toUpperCase());
    notifyListeners();
  }

  /// "Toyota Aqua"
  String get carName =>
      [carBrand, carModelName].where((p) => p.isNotEmpty).join(' ');

  /// The driver's first name, used in greetings (empty when not set).
  String get userName => _prefs.getString('userName') ?? '';
  set userName(String v) {
    _prefs.setString('userName', v.trim());
    notifyListeners();
  }

  /// The driver's own car photo (replaces the built-in picture).
  String? get carImagePath => _prefs.getString('carImagePath');
  set carImagePath(String? v) {
    // Another photo has its wheels somewhere else.
    if (v != carImagePath) _prefs.remove('carWheels');
    v == null
        ? _prefs.remove('carImagePath')
        : _prefs.setString('carImagePath', v);
    notifyListeners();
  }

  /// Where the wheels are on the own photo; null until the driver sets them.
  CarWheels? get carWheels =>
      CarWheels.fromList(_prefs.getStringList('carWheels'));
  set carWheels(CarWheels? v) {
    v == null
        ? _prefs.remove('carWheels')
        : _prefs.setStringList('carWheels', v.toList());
    notifyListeners();
  }

  /// The paint of the built-in car (see [carId]), by name, or null when no
  /// built-in car is chosen.
  String? get carPhoto => _prefs.getString('carPhoto');
  set carPhoto(String? v) {
    v == null ? _prefs.remove('carPhoto') : _prefs.setString('carPhoto', v);
    notifyListeners();
  }

  /// Which built-in car (see `builtInCars`); null is the Toyota Aqua, the
  /// only one there was at first.
  String? get carId => _prefs.getString('carId');
  set carId(String? v) {
    v == null ? _prefs.remove('carId') : _prefs.setString('carId', v);
    notifyListeners();
  }

  /// The built-in car to draw, or the one from a car file; null for none.
  CarPaint? get carPaint =>
      carId == fileCarId ? _fileCarPaint() : builtInPaint(carId, carPhoto);

  /// The folder a car file was unpacked into (see [useCarFile]).
  String? get carFile => _prefs.getString('carFile');

  String? _readFolder;
  CarPaint? _readPaint;

  CarPaint? _fileCarPaint() {
    final folder = carFile;
    if (folder == null || carPhoto == null) return null;
    if (folder != _readFolder) {
      _readFolder = folder;
      _readPaint = null;
      try {
        final text = File('$folder/car.txt').readAsStringSync();
        final car = fileCar(folder, text);
        if (car != null) _readPaint = paintsOf(car).firstOrNull;
      } on FileSystemException {
        // Deleted: no car.
      }
    }
    return _readPaint;
  }

  /// Shows the car from the car file unpacked into [folder]. Returns it, or
  /// null when the folder holds no car. Fills in the car's name and year if
  /// none was typed.
  CarPaint? useCarFile(String folder) {
    final text = File('$folder/car.txt').readAsStringSync();
    final car = fileCar(folder, text);
    final paint = car == null ? null : paintsOf(car).firstOrNull;
    if (car == null || paint == null) return null;
    _prefs.setString('carFile', folder);
    _readFolder = null;
    if (carName.isEmpty) {
      carBrand = car.brand;
      carModelName = car.model;
      if (carYear.isEmpty && car.from != 0) carYear = '${car.from}';
    }
    carImagePath = null;
    useCarPaint(paint);
    return paint;
  }

  /// Shows built-in car [paint], and makes the accent its colour.
  void useCarPaint(CarPaint paint) {
    _prefs.setString('carId', paint.car.id);
    _prefs.setInt('carColor', paint.color.toARGB32());
    carPhoto = paint.name;
  }

  /// A car picture is chosen.
  bool get hasCarPicture => carImagePath != null || carPhoto != null;

  /// How far the driver has turned the built-in car, in degrees from its
  /// right side (see [CarSide]).
  int get carAngle => _prefs.getInt('carAngle') ?? 0;
  set carAngle(int v) {
    _prefs.setInt('carAngle', v);
    notifyListeners();
  }

  /// The side of the built-in car to show: the chosen one, or the right side
  /// while the paint has no picture of it.
  CarSide get carSide {
    final paint = carPaint;
    final angle = paint != null && paint.turns
        ? CarPaint.nearestStep(carAngle)
        : carAngle;
    return (paint?.sides ?? const <CarSide>[]).firstWhere(
      (v) => v.angle == angle,
      orElse: () => CarSide.right,
    );
  }

  /// The angle to show instead of [carSide] when the driver stopped the car
  /// between two sides; null at a side, or while the paint has no picture.
  int? get carTurn {
    final angle = CarPaint.nearestStep(carAngle);
    return carPaint?.turnImage(angle) == null ? null : angle;
  }

  /// Mirror the own photo so the car faces left like the built-in ones.
  bool get carImageFlip => _prefs.getBool('carImageFlip') ?? false;
  set carImageFlip(bool v) {
    _prefs.setBool('carImageFlip', v);
    notifyListeners();
  }

  /// The car's wheels turn on screen while you drive.
  bool get turningWheels => _prefs.getBool('turningWheels') ?? true;
  set turningWheels(bool v) {
    _prefs.setBool('turningWheels', v);
    notifyListeners();
  }

  /// The car on screen dips, squats and bounces as you drive.
  bool get bodyMovement => _prefs.getBool('bodyMovement') ?? true;
  set bodyMovement(bool v) {
    _prefs.setBool('bodyMovement', v);
    notifyListeners();
  }

  Suspension get suspension => Suspension.values.firstWhere(
    (v) => v.name == _prefs.getString('suspension'),
    orElse: () => Suspension.natural,
  );
  set suspension(Suspension v) {
    _prefs.setString('suspension', v.name);
    notifyListeners();
  }

  int _custom(String key, int Function(Suspension) of) =>
      suspension == Suspension.custom
      ? _prefs.getInt(key) ?? 100
      : of(suspension);

  /// Braking dive, acceleration squat and road bounce in percent.
  int get brakeDive => _custom('brakeDive', (s) => s.dive);
  int get accelSquat => _custom('accelSquat', (s) => s.squat);
  int get roadBounce => _custom('roadBounce', (s) => s.bounce);

  /// Moving one slider switches to Custom, starting from the current preset.
  void setSuspensionAmount(String key, int v) {
    if (suspension != Suspension.custom) {
      _prefs.setInt('brakeDive', brakeDive);
      _prefs.setInt('accelSquat', accelSquat);
      _prefs.setInt('roadBounce', roadBounce);
      _prefs.setString('suspension', Suspension.custom.name);
    }
    _prefs.setInt(key, v);
    notifyListeners();
  }

  /// At night the road slides past in the headlights while you drive.
  bool get nightRoad => _prefs.getBool('nightRoad') ?? true;
  set nightRoad(bool v) {
    _prefs.setBool('nightRoad', v);
    notifyListeners();
  }

  /// Link to update.json built into this copy by tool/release.sh (from
  /// tool/release.conf). Empty in builds made without it.
  static const builtInUpdateUrl = String.fromEnvironment('UPDATE_URL');

  /// Link to update.json for "Check for updates": the built-in one, unless
  /// one was typed in Settings (only offered when there's none built in).
  String get updateUrl {
    final own = _prefs.getString('updateUrl') ?? '';
    return own.isNotEmpty ? own : builtInUpdateUrl;
  }

  /// Look for a new version once a day and say so on the home screen.
  bool get autoUpdateCheck => _prefs.getBool('autoUpdateCheck') ?? true;
  set autoUpdateCheck(bool v) {
    _prefs.setBool('autoUpdateCheck', v);
    notifyListeners();
  }

  /// When the last automatic check ran (ms since epoch).
  int get lastUpdateCheck => _prefs.getInt('lastUpdateCheck') ?? 0;
  set lastUpdateCheck(int v) => _prefs.setInt('lastUpdateCheck', v);

  /// A build the driver said "later" to: not announced again.
  int get skippedUpdateBuild => _prefs.getInt('skippedUpdateBuild') ?? 0;
  set skippedUpdateBuild(int v) => _prefs.setInt('skippedUpdateBuild', v);

  /// A build whose "Update to …" pill was closed on the home screen: the
  /// pill comes back only for a newer one.
  int get updatePillHiddenBuild => _prefs.getInt('updatePillHiddenBuild') ?? 0;
  set updatePillHiddenBuild(int v) {
    _prefs.setInt('updatePillHiddenBuild', v);
    notifyListeners();
  }

  set updateUrl(String v) {
    _prefs.setString('updateUrl', v.trim());
    notifyListeners();
  }

  /// Hide Android's status and navigation bars.
  bool get fullScreen => _prefs.getBool('fullScreen') ?? true;
  set fullScreen(bool v) {
    _prefs.setBool('fullScreen', v);
    applyFullScreen();
    notifyListeners();
  }

  void applyFullScreen() => SystemChrome.setEnabledSystemUIMode(
    fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
  );

  /// The look of the welcome screen.
  SplashStyle get splashStyle =>
      SplashStyle.values.asNameMap()[_prefs.getString('splashStyle')] ??
      SplashStyle.headlights;
  set splashStyle(SplashStyle v) {
    _prefs.setString('splashStyle', v.name);
    notifyListeners();
  }

  /// Show the welcome screen each time the launcher opens or the car starts.
  bool get startSplash => _prefs.getBool('startSplash') ?? true;
  set startSplash(bool v) {
    _prefs.setBool('startSplash', v);
    notifyListeners();
  }

  /// Seconds the welcome screen stays up.
  int get splashSeconds => _prefs.getInt('splashSeconds') ?? 4;
  set splashSeconds(int v) {
    _prefs.setInt('splashSeconds', v);
    notifyListeners();
  }

  // ---- Volume extras -------------------------------------------------------

  /// A volume button in the top bar: its ring shows the level.
  bool get volumeButton => _prefs.getBool('volumeButton') ?? true;
  set volumeButton(bool v) {
    _prefs.setBool('volumeButton', v);
    notifyListeners();
  }

  /// Two fingers up or down anywhere on the home screen change the volume.
  bool get twoFingerVolume => _prefs.getBool('twoFingerVolume') ?? true;
  set twoFingerVolume(bool v) {
    _prefs.setBool('twoFingerVolume', v);
    notifyListeners();
  }

  /// Two fingers right or left: next or previous song or station.
  bool get twoFingerMusic => _prefs.getBool('twoFingerMusic') ?? true;
  set twoFingerMusic(bool v) {
    _prefs.setBool('twoFingerMusic', v);
    notifyListeners();
  }

  /// The volume keys show the launcher's pop-up instead of Android's.
  bool get ownVolumePopup => _prefs.getBool('ownVolumePopup') ?? true;
  set ownVolumePopup(bool v) {
    _prefs.setBool('ownVolumePopup', v);
    notifyListeners();
  }

  // ---- Welcome voice (spoken when the car starts) ---------------------------

  /// Speak a recorded welcome after the welcome screen when the car starts.
  bool get welcomeVoice => _prefs.getBool('welcomeVoice') ?? true;
  set welcomeVoice(bool v) {
    _prefs.setBool('welcomeVoice', v);
    notifyListeners();
  }

  WelcomeSpeaker get welcomeSpeaker =>
      WelcomeSpeaker.values.asNameMap()[_prefs.getString('welcomeSpeaker')] ??
      WelcomeSpeaker.woman;
  set welcomeSpeaker(WelcomeSpeaker v) {
    _prefs.setString('welcomeSpeaker', v.name);
    notifyListeners();
  }

  WelcomeChime get welcomeChime =>
      WelcomeChime.values.asNameMap()[_prefs.getString('welcomeChime')] ??
      WelcomeChime.twoTone;
  set welcomeChime(WelcomeChime v) {
    _prefs.setString('welcomeChime', v.name);
    notifyListeners();
  }

  WelcomeGreeting get welcomeGreeting =>
      WelcomeGreeting.values.asNameMap()[_prefs.getString('welcomeGreeting')] ??
      WelcomeGreeting.timeOfDay;
  set welcomeGreeting(WelcomeGreeting v) {
    _prefs.setString('welcomeGreeting', v.name);
    notifyListeners();
  }

  WelcomeCarLine get welcomeCarLine =>
      WelcomeCarLine.values.asNameMap()[_prefs.getString('welcomeCarLine')] ??
      WelcomeCarLine.welcome;
  set welcomeCarLine(WelcomeCarLine v) {
    _prefs.setString('welcomeCarLine', v.name);
    notifyListeners();
  }

  /// Ids of the checks the voice asks for ([WelcomeScript.checks]).
  Set<String> get welcomeChecks =>
      _prefs.getStringList('welcomeChecks')?.toSet() ??
      WelcomeScript.defaultChecks;
  set welcomeChecks(Set<String> v) {
    _prefs.setStringList('welcomeChecks', v.toList());
    notifyListeners();
  }

  WelcomeEnding get welcomeEnding =>
      WelcomeEnding.values.asNameMap()[_prefs.getString('welcomeEnding')] ??
      WelcomeEnding.pleasant;
  set welcomeEnding(WelcomeEnding v) {
    _prefs.setString('welcomeEnding', v.name);
    notifyListeners();
  }

  /// Speak expiry reminders for the car papers when the car starts.
  bool get spokenReminders => _prefs.getBool('spokenReminders') ?? true;
  set spokenReminders(bool v) {
    _prefs.setBool('spokenReminders', v);
    notifyListeners();
  }

  ReminderOften get reminderOften =>
      ReminderOften.values.asNameMap()[_prefs.getString('reminderOften')] ??
      ReminderOften.countdown;
  set reminderOften(ReminderOften v) {
    _prefs.setString('reminderOften', v.name);
    notifyListeners();
  }

  /// Speak the reminder for [p] (when its date is set).
  bool paperSpoken(Paper p) => _prefs.getBool('paperSpeak_${p.id}') ?? true;
  void setPaperSpoken(Paper p, bool v) {
    _prefs.setBool('paperSpeak_${p.id}', v);
    notifyListeners();
  }

  /// When [p]'s reminder was last heard, and how many days were left then.
  (DateTime, int)? paperLastSpoken(Paper p) {
    final raw = _prefs.getString('paperSaid_${p.id}')?.split('|');
    if (raw == null || raw.length != 2) return null;
    final day = DateTime.tryParse(raw[0]), left = int.tryParse(raw[1]);
    return day == null || left == null ? null : (day, left);
  }

  void setPaperLastSpoken(Paper p, DateTime day, int left) => _prefs.setString(
    'paperSaid_${p.id}',
    '${DateUtils.dateOnly(day).toIso8601String()}|$left',
  );

  /// The downloaded recording of a voice: its version, or null when it is
  /// not on this player (see voice_pack.dart).
  int? voicePackVersion(String speaker) => _prefs.getInt('voicePack_$speaker');
  int? voicePackBytes(String speaker) =>
      _prefs.getInt('voicePackBytes_$speaker');
  void setVoicePack(String speaker, int? version, int? bytes) {
    version == null
        ? _prefs.remove('voicePack_$speaker')
        : _prefs.setInt('voicePack_$speaker', version);
    bytes == null
        ? _prefs.remove('voicePackBytes_$speaker')
        : _prefs.setInt('voicePackBytes_$speaker', bytes);
    notifyListeners();
  }

  /// A voice was downloaded once; it isn't downloaded again unasked.
  bool get voiceAutoDone => _prefs.getBool('voiceAutoDone') ?? false;
  set voiceAutoDone(bool v) => _prefs.setBool('voiceAutoDone', v);

  /// Percent of the music volume.
  int get welcomeVolume => _prefs.getInt('welcomeVolume') ?? 80;
  set welcomeVolume(int v) {
    _prefs.setInt('welcomeVolume', v.clamp(10, 100));
    notifyListeners();
  }

  /// Fill unassigned dock slots with the first installed candidate app.
  void fillDockDefaults(List<AppInfo> apps) {
    final installed = {for (final a in apps) a.package};
    for (final slot in dockSlots) {
      if (_prefs.getBool('dock_${slot.id}_set') == true) continue;
      String? pick;
      for (final c in slot.candidates) {
        if (installed.contains(c)) {
          pick = c;
          break;
        }
      }
      // Fall back to matching the slot name against app labels.
      pick ??= apps
          .where(
            (a) => a.label.toLowerCase().contains(slot.label.toLowerCase()),
          )
          .map((a) => a.package)
          .firstOrNull;
      // Fall back to the launcher's own player.
      if (pick == null && slot.id == 'music') pick = 'builtin:music';
      if (pick == null && slot.id == 'radio') pick = 'builtin:radio';
      if (pick == null && slot.id == 'phone') pick = 'builtin:phone';
      if (pick != null && pick != dockApp(slot.id)) {
        _prefs.setString('dock_${slot.id}', pick);
      }
    }
    // Always notify: the dock needs to redraw with app icons once the list is loaded.
    notifyListeners();
  }
}
