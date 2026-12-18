import 'map_style.dart';
import 'settings.dart';

/// Every setting the admin website can change, and the values it may have.
///
/// This is the only list. The website reads a copy, admin/public/catalog.json,
/// which `UPDATE_CATALOG=1 flutter test test/remote_catalog_test.dart` writes
/// again after a change here.
///
/// Leave out anything private or about one particular car: addresses, number
/// plate, child lock PIN, paired devices, trips. The website's settings can be
/// read by anyone who knows the database address.
class RemoteSetting {
  const RemoteSetting(this.key, this.label, this.options, {this.help = ''});

  /// The name it is saved under in [AppSettings].
  final String key;
  final String label;
  final String help;

  /// Value → what the website calls it.
  final Map<Object, String> options;

  static const _onOff = {true: 'On', false: 'Off'};
  const RemoteSetting.onOff(this.key, this.label, {this.help = ''})
    : options = _onOff;

  bool get isSwitch => identical(options, _onOff);

  /// [raw] from the website as the value to save, or null when this version
  /// of the launcher doesn't know it. JSON has one kind of number, so 2 also
  /// matches the option 2.0.
  Object? accept(Object? raw) {
    for (final o in options.keys) {
      if (o == raw) return o;
    }
    return null;
  }
}

/// The layouts drivers can choose from. Not a saved setting of its own.
const offeredLayoutsKey = 'offeredLayouts';

Map<Object, String> _minutes(List<int> values) => {
  for (final v in values) v: v == 0 ? 'Off' : '$v min',
};

final Map<String, List<RemoteSetting>> remoteCatalog = {
  'Look': [
    RemoteSetting('layout', 'Home layout', {
      for (final l in HomeLayout.available) l.name: l.label,
    }),
    RemoteSetting(
      'theme',
      'Theme',
      {
        ThemeChoice.auto.index: 'Auto',
        ThemeChoice.followCar.index: 'Follow car',
        ThemeChoice.day.index: 'Day',
        ThemeChoice.night.index: 'Night',
      },
      help:
          'Auto goes dark after sunset. Follow car uses the headlights or the '
          'head unit\'s night mode.',
    ),
    RemoteSetting('accent', 'Accent colour', {
      for (final a in AccentChoice.values) a.name: a.label,
    }),
    RemoteSetting('mapStyle', 'Map style', {
      for (final m in MapStyle.values) m.name: m.label,
    }, help: 'Colours of the trip map.'),
    const RemoteSetting('flatCards', 'Panels', {true: 'Flat', false: 'Glass'}),
    const RemoteSetting.onOff(
      'homeCarData',
      'Car data on the home screen',
      help: 'Coolant, battery and fuel economy over the car.',
    ),
    const RemoteSetting.onOff(
      'speedColors',
      'Speed colours',
      help: 'Halo\'s speed dial changes colour as the car speeds up.',
    ),
    const RemoteSetting.onOff(
      'fullScreen',
      'Full screen',
      help: 'Hides Android\'s status and navigation bars.',
    ),
    RemoteSetting(
      'screensaverMinutes',
      'Screensaver',
      _minutes(const [0, 1, 3, 5, 10]),
      help: 'A dim clock after this long without a touch while parked.',
    ),
  ],
  'Car on screen': [
    const RemoteSetting.onOff('turningWheels', 'Turning wheels'),
    const RemoteSetting.onOff(
      'bodyMovement',
      'Body movement',
      help: 'The car dips when braking and squats when pulling away.',
    ),
    RemoteSetting('suspension', 'Suspension', {
      for (final s in Suspension.values)
        if (s != Suspension.custom) s.name: s.label,
    }),
    const RemoteSetting.onOff(
      'nightRoad',
      'Road in the headlights',
      help: 'At night the road slides past while driving.',
    ),
  ],
  'Welcome and car start': [
    const RemoteSetting.onOff('startSplash', 'Welcome screen'),
    RemoteSetting('splashStyle', 'Welcome style', {
      for (final s in SplashStyle.values) s.name: s.label,
    }),
    const RemoteSetting('splashSeconds', 'Show welcome for', {
      3: '3 seconds',
      4: '4 seconds',
      6: '6 seconds',
      8: '8 seconds',
    }),
    const RemoteSetting.onOff('startMusic', 'Car start: resume the music'),
    const RemoteSetting.onOff('startRadio', 'Car start: play the radio'),
    const RemoteSetting.onOff('startNav', 'Car start: open navigation'),
    const RemoteSetting.onOff(
      'startEndHome',
      'Car start: open Car Launcher last',
    ),
  ],
  'Volume': [
    const RemoteSetting.onOff('volumeButton', 'Volume button in the top bar'),
    const RemoteSetting.onOff(
      'twoFingerVolume',
      'Two fingers up or down for volume',
    ),
    const RemoteSetting.onOff(
      'twoFingerMusic',
      'Two fingers right or left for next or previous',
    ),
    const RemoteSetting.onOff('ownVolumePopup', 'Our volume pop-up'),
  ],
  'Swipe gestures': [
    for (final s in Swipe.values)
      RemoteSetting('swipe_${s.name}', s.label, {
        for (final a in GestureAction.values) a.name: a.label,
      }),
  ],
  'Driving': [
    const RemoteSetting('miles', 'Units', {
      false: 'km/h and km',
      true: 'mph and miles',
    }),
    const RemoteSetting.onOff(
      'roadLimits',
      'Road speed limits',
      help: 'The road\'s limit beside the speed, from OpenStreetMap.',
    ),
    RemoteSetting('limitMargin', 'Warn when over by', {
      for (final v in const [0, 3, 5, 10, 15])
        v: v == 0 ? 'Right at the limit' : '$v km/h',
    }),
    RemoteSetting(
      'speedLimit',
      'Speed alert',
      {
        for (final v in const [0, 50, 60, 70, 80, 90, 100, 110, 120])
          v: v == 0 ? 'Off' : '$v km/h',
      },
      help: 'Used where the road\'s own limit isn\'t known.',
    ),
    const RemoteSetting.onOff('resetTripOnStart', 'Reset trip on car start'),
    RemoteSetting('breakHours', 'Break reminder', {
      0.0: 'Off',
      1.0: '1 hour',
      1.5: '1½ hours',
      2.0: '2 hours',
      3.0: '3 hours',
    }),
    const RemoteSetting.onOff('lightsReminder', 'Headlights reminder'),
    const RemoteSetting.onOff('driveScoreTips', 'Drive score and tips'),
    RemoteSetting('lowFuelKm', 'Low fuel warning', {
      for (final v in const [0, 30, 50, 80, 100]) v: v == 0 ? 'Off' : '$v km',
    }),
  ],
  'Messages and sound': [
    const RemoteSetting.onOff('messagePopups', 'Message pop-ups'),
    const RemoteSetting('messageRead', 'Read messages aloud', {
      0: 'Off',
      1: 'Who it\'s from',
      2: 'Whole message',
    }),
    const RemoteSetting('speedVolume', 'Volume goes up with speed', {
      0: 'Off',
      1: 'Gentle',
      2: 'Normal',
      3: 'Strong',
    }),
  ],
  'Screen': [
    const RemoteSetting.onOff(
      'autoBrightness',
      'Automatic brightness',
      help: 'Works only where the driver has given Android\'s permission.',
    ),
    RemoteSetting('dayBrightness', 'Day brightness', {
      for (final v in const [60, 80, 100]) v: '$v%',
    }),
    RemoteSetting('nightBrightness', 'Night brightness', {
      for (final v in const [10, 20, 35, 50]) v: '$v%',
    }),
    const RemoteSetting.onOff(
      'floatingSpeed',
      'Speed bubble over other apps',
      help: 'Works only where the driver has given Android\'s permission.',
    ),
    const RemoteSetting('floatingSize', 'Bubble size', {
      72: 'Small',
      96: 'Medium',
      128: 'Large',
    }),
  ],
  'Reverse camera': [
    const RemoteSetting.onOff('autoCamera', 'Open when reversing'),
    const RemoteSetting('cameraHoldSec', 'Keep showing after reversing', {
      0: 'Close at once',
      3: '3 seconds',
      5: '5 seconds',
      10: '10 seconds',
    }),
    const RemoteSetting.onOff('guideLines', 'Guide lines'),
    const RemoteSetting.onOff('bendingLines', 'Bending guide lines'),
    const RemoteSetting.onOff('reverseBeeps', 'Reversing beeps'),
    RemoteSetting('reverseMusic', 'Music while reversing', {
      for (final m in ReverseMusic.values) m.name: m.label,
    }),
  ],
};

final Map<String, RemoteSetting> remoteSettings = {
  for (final group in remoteCatalog.values)
    for (final s in group) s.key: s,
};

/// What the website reads.
Map<String, Object> catalogJson() => {
  'layouts': {for (final l in HomeLayout.available) l.name: l.label},
  'accents': {
    for (final a in AccentChoice.values)
      if (a.color != null)
        a.name:
            '#${(a.color!.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
  },
  'groups': [
    for (final g in remoteCatalog.entries)
      {
        'title': g.key,
        'settings': [
          for (final s in g.value)
            {
              'key': s.key,
              'label': s.label,
              if (s.help.isNotEmpty) 'help': s.help,
              if (s.isSwitch) 'switch': true,
              'options': [
                for (final o in s.options.entries) [o.key, o.value],
              ],
            },
        ],
      },
  ],
};
