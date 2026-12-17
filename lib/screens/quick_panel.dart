import 'package:flutter/material.dart';

import 'camera_screen.dart';

import '../services/child_lock.dart';
import '../services/extra_bridge.dart';
import '../services/more_bridge.dart';
import '../services/phone_link.dart';
import '../services/settings.dart';
import '../services/trip_log.dart';
import '../services/voice.dart';
import '../widgets/dash_card.dart';
import '../widgets/place_search.dart';
import 'fuel_qr_screen.dart';
import 'nearby_screen.dart';
import 'phone_screen.dart';
import 'settings_screen.dart';
import 'trips_screen.dart';

/// Pull-down panel with big buttons: Wi-Fi, Bluetooth, hotspot, volume,
/// brightness, do-not-disturb and shortcuts.
Future<void> showQuickPanel(BuildContext context) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close',
  barrierColor: Colors.black54,
  transitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (_, _, _) =>
      const Align(alignment: Alignment.topCenter, child: QuickPanel()),
  transitionBuilder: (_, a, _, child) => SlideTransition(
    position: Tween(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
    child: child,
  ),
);

/// Opens the two apps chosen for split screen, or says where to choose them.
Future<void> openSplitScreen(ScaffoldMessengerState messenger) async {
  final s = AppSettings.instance;
  final l = s.splitLeft, r = s.splitRight;
  final ok =
      l != null &&
      r != null &&
      !l.startsWith('builtin:') &&
      !r.startsWith('builtin:') &&
      await Extra.launchSplit(l, r);
  if (ok) return;
  messenger.showSnackBar(
    const SnackBar(
      content: Text(
        'Choose two installed apps for split screen in Settings → Driving',
      ),
    ),
  );
}

class QuickPanel extends StatefulWidget {
  const QuickPanel({super.key});

  @override
  State<QuickPanel> createState() => _QuickPanelState();
}

class _QuickPanelState extends State<QuickPanel> with WidgetsBindingObserver {
  Map<String, dynamic> _q = {};
  double? _volume, _bright;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from a system panel: the state may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final q = await More.quickState();
    if (!mounted) return;
    setState(() {
      _q = q;
      _volume = null;
      _bright = null;
    });
  }

  bool _b(String k) => _q[k] == true;

  /// Flips the button straight away, then checks the real state once the
  /// system has caught up. (When Android only allows opening its own panel,
  /// the state is read again on return.)
  Future<void> _after(String key, Future<bool> f) async {
    final before = _b(key);
    setState(() => _q = {..._q, key: !before});
    if (await f) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) _refresh();
    } else if (mounted) {
      setState(() => _q = {..._q, key: before});
    }
  }

  void _open(Widget w) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    final maxVol = ((_q['maxVolume'] as num?) ?? 15).toDouble();
    final vol = _volume ?? ((_q['volume'] as num?) ?? 0).toDouble();
    final bright = _bright ?? ((_q['brightness'] as num?) ?? 128).toDouble();
    final nav = s.dockApp('nav');
    final navPkg = nav == null || nav.startsWith('builtin:') ? null : nav;
    final parked = TripLog.instance.parked;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 10, 40, 0),
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          elevation: 16,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Toggle(
                            icon: Icons.wifi_rounded,
                            label: 'Wi-Fi',
                            on: _b('wifi'),
                            onTap: () => _after('wifi', More.toggleWifi()),
                          ),
                        ),
                        Expanded(
                          child: _Toggle(
                            icon: Icons.bluetooth_rounded,
                            label: 'Bluetooth',
                            on: _b('bluetooth'),
                            onTap: () =>
                                _after('bluetooth', More.toggleBluetooth()),
                          ),
                        ),
                        Expanded(
                          child: _Toggle(
                            icon: Icons.wifi_tethering_rounded,
                            label: 'Hotspot',
                            on: false,
                            onTap: More.openHotspot,
                          ),
                        ),
                        Expanded(
                          child: _Toggle(
                            icon: Icons.signal_cellular_alt_rounded,
                            label: 'Internet',
                            on: false,
                            onTap: More.openInternet,
                          ),
                        ),
                        Expanded(
                          child: _Toggle(
                            icon: Icons.do_not_disturb_on_rounded,
                            label: 'Do not disturb',
                            on: _b('dnd'),
                            onTap: () => _after('dnd', More.setDnd(!_b('dnd'))),
                          ),
                        ),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: s,
                            builder: (_, _) => _Toggle(
                              icon: switch (s.theme) {
                                ThemeChoice.auto =>
                                  Icons.brightness_auto_rounded,
                                ThemeChoice.day => Icons.light_mode_rounded,
                                ThemeChoice.night => Icons.dark_mode_rounded,
                                ThemeChoice.followCar =>
                                  Icons.directions_car_rounded,
                              },
                              label: switch (s.theme) {
                                ThemeChoice.auto => 'Auto theme',
                                ThemeChoice.day => 'Day',
                                ThemeChoice.night => 'Night',
                                ThemeChoice.followCar => 'Follow car',
                              },
                              on: s.theme != ThemeChoice.auto,
                              onTap: () => s.theme =
                                  ThemeChoice.values[(s.theme.index + 1) %
                                      ThemeChoice.values.length],
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: s,
                            builder: (_, _) => _Toggle(
                              icon: Icons.speed_rounded,
                              label: 'Speed bubble',
                              on: s.floatingSpeed,
                              onTap: () => s.floatingSpeed = !s.floatingSpeed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SliderRow(
                      icon: vol == 0
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      label: 'Volume',
                      value: vol.clamp(0, maxVol),
                      max: maxVol,
                      onChanged: (v) {
                        setState(() => _volume = v);
                        Extra.setVolume(v.round());
                      },
                    ),
                    const SizedBox(height: 6),
                    if (_q['canWrite'] == false)
                      ListTile(
                        leading: Icon(
                          Icons.brightness_6_rounded,
                          color: accent,
                          size: 30,
                        ),
                        title: Text('Brightness', style: t.titleMedium),
                        trailing: TextButton(
                          onPressed: Extra.openWriteSettings,
                          child: const Text('Allow changing brightness'),
                        ),
                      )
                    else
                      _SliderRow(
                        icon: Icons.brightness_6_rounded,
                        label: 'Brightness',
                        value: bright.clamp(5, 255),
                        min: 5,
                        max: 255,
                        onChanged: (v) {
                          setState(() => _bright = v);
                          Extra.setBrightness(v.round());
                        },
                      ),
                    const Divider(height: 28),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        _Shortcut(Icons.home_rounded, 'Go home', () {
                          if (s.homeAddress.isEmpty) {
                            _open(
                              const SettingsScreen(
                                section: SettingsSection.driving,
                              ),
                            );
                          } else {
                            Navigator.pop(context);
                            More.navigate(s.homeAddress, package: navPkg);
                          }
                        }),
                        _Shortcut(Icons.work_rounded, 'Go to work', () {
                          if (s.workAddress.isEmpty) {
                            _open(
                              const SettingsScreen(
                                section: SettingsSection.driving,
                              ),
                            );
                          } else {
                            Navigator.pop(context);
                            More.navigate(s.workAddress, package: navPkg);
                          }
                        }),
                        _Shortcut(Icons.search_rounded, 'Find a place', () {
                          final ctx = Navigator.of(context).context;
                          Navigator.pop(context);
                          searchPlace(ctx);
                        }),
                        _Shortcut(
                          Icons.near_me_rounded,
                          'Nearby',
                          () => _open(const NearbyScreen()),
                        ),
                        _Shortcut(
                          Icons.local_parking_rounded,
                          'Parked car',
                          () {
                            if (parked == null) {
                              _open(const TripsScreen(tab: TripsTab.parked));
                            } else {
                              Navigator.pop(context);
                              More.showPlace(
                                parked.lat,
                                parked.lng,
                                label: 'Parked car',
                                package: navPkg,
                              );
                            }
                          },
                        ),
                        _Shortcut(
                          Icons.videocam_rounded,
                          'Reverse camera',
                          () => _open(const CameraScreen()),
                        ),
                        _Shortcut(Icons.mic_rounded, 'Voice', () {
                          final ctx = Navigator.of(context).context;
                          Navigator.pop(context);
                          Voice.listen(ctx);
                        }),
                        _Shortcut(
                          Icons.phone_iphone_rounded,
                          'CarPlay / Android Auto',
                          () async {
                            Navigator.pop(context);
                            if (!await PhoneLink.open() && context.mounted) {
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const SettingsScreen(
                                    section: SettingsSection.phoneLink,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        _Shortcut(
                          Icons.phone_rounded,
                          'Phone',
                          () => _open(const PhoneScreen()),
                        ),
                        _Shortcut(
                          Icons.route_rounded,
                          'Trips & fuel',
                          () => _open(const TripsScreen()),
                        ),
                        _Shortcut(
                          Icons.qr_code_2_rounded,
                          'Fuel QR',
                          () => _open(const FuelQrScreen()),
                        ),
                        _Shortcut(
                          Icons.vertical_split_rounded,
                          'Split screen',
                          () {
                            final messenger = ScaffoldMessenger.of(context);
                            Navigator.pop(context);
                            openSplitScreen(messenger);
                          },
                        ),
                        _Shortcut(Icons.lock_rounded, 'Child lock', () {
                          Navigator.pop(context);
                          ChildLock.instance.lock();
                        }),
                        _Shortcut(
                          Icons.settings_rounded,
                          'Settings',
                          () => _open(const SettingsScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 34,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Material(
        color: on
            ? accent
            : (dark ? Colors.white : Colors.black).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Column(
              children: [
                Icon(icon, size: 32, color: on ? Colors.white : null),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 0,
  });

  final IconData icon;
  final String label;
  final double value, min, max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: accent, size: 30),
      const SizedBox(width: 12),
      SizedBox(
        width: 110,
        child: Text(label, style: Theme.of(context).textTheme.titleMedium),
      ),
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 14,
            activeTrackColor: accent,
            thumbColor: accent,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
          ),
          child: Slider(value: value, min: min, max: max, onChanged: onChanged),
        ),
      ),
    ],
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    avatar: Icon(icon, color: accent),
    label: Text(
      label,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    onPressed: onTap,
  );
}
