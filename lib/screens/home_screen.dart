import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'camera_screen.dart';
import 'package:intl/intl.dart';

import '../services/app_update.dart';
import '../services/child_lock.dart';
import '../services/drive_tracker.dart';
import '../services/extra_bridge.dart';
import '../services/floating_speed.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/volume.dart';
import '../widgets/volume_popup.dart';
import '../services/voice.dart';
import '../services/setup_status.dart';
import '../widgets/youtube_card.dart';
import 'youtube_layout.dart';
import '../widgets/dash_card.dart';
import '../widgets/dock.dart';
import '../widgets/door_status.dart';
import '../widgets/message_popup.dart';
import '../widgets/notice_banner.dart';
import '../widgets/scaled_sheet.dart';
import 'apps_screen.dart';
import 'cockpit_layouts.dart';
import 'halo_layout.dart';
import 'portrait_panel.dart';
import 'more_layouts.dart';
import 'new_layouts.dart';
import 'premium_layouts.dart';
import 'media_screen.dart';
import 'phone_screen.dart';
import 'quick_panel.dart';
import 'settings_screen.dart';
import 'widgets_layout.dart';
import 'screensaver.dart';
import 'setup_screen.dart';
import 'settings_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.night});

  final bool night;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _twoFingers = TwoFingers();

  Timer? _idle;
  DateTime _lastTouch = DateTime.now();

  /// Opens the clock screensaver after the chosen idle time while parked.
  void _checkIdle() {
    final mins = AppSettings.instance.screensaverMinutes;
    if (mins <= 0 || !mounted) return;
    final idle = DateTime.now().difference(_lastTouch);
    final route = ModalRoute.of(context);
    if (idle >= Duration(minutes: mins) &&
        !YoutubeCard.isOpen &&
        DriveTracker.instance.speedKmh < 3 &&
        (route?.isCurrent ?? false)) {
      Screensaver.show(context).then((_) => _lastTouch = DateTime.now());
    }
  }

  @override
  void initState() {
    super.initState();
    _idle = Timer.periodic(const Duration(seconds: 15), (_) => _checkIdle());
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.apps().then(AppSettings.instance.fillDockDefaults);
    SetupStatus.instance.refresh();
    if (!AppSettings.instance.setupSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) SetupScreen.open(context);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SetupStatus.instance.refresh();
      FloatingSpeed.retry();
      _lastTouch = DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) {
    final night = widget.night;
    final wallpaper = AppSettings.instance.wallpaperPath;
    return PopScope(
      canPop: false, // a launcher never closes on Back
      child: Listener(
        onPointerDown: (_) => _lastTouch = DateTime.now(),
        child: Scaffold(
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(
              image: wallpaper == null
                  ? null
                  : DecorationImage(
                      image: FileImage(File(wallpaper)),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(
                          alpha: AppSettings.instance.wallpaperDim,
                        ),
                        BlendMode.darken,
                      ),
                    ),
              gradient: wallpaper != null
                  ? null
                  : night
                  ? CockpitLook.nightBackground
                  : CockpitLook.dayBackground,
            ),
            child: Stack(
              children: [
                SafeArea(
                  child: ListenableBuilder(
                    listenable: AppSettings.instance,
                    builder: (context, _) {
                      final layout = AppSettings.instance.layout;
                      // The full-screen layouts scale themselves; the others
                      // are scaled here, so every layout looks the same on
                      // every screen size.
                      final home = ScaledSheet(
                        enabled: !layout.fullScreen,
                        builder: (context, _, _) => Padding(
                          padding: layout.fullScreen
                              ? EdgeInsets.zero
                              : const EdgeInsets.fromLTRB(18, 8, 18, 12),
                          child: Builder(
                            builder: (context) {
                              // Layouts with a big centre piece use the slimmer clock and
                              // the dock with the music player built in.
                              final slim =
                                  layout == HomeLayout.calm ||
                                  layout == HomeLayout.sport;
                              final key = ValueKey(layout);
                              final pill = _SetupPill(
                                color: CockpitLook.of(
                                  layout,
                                  night: night,
                                ).accent,
                              );
                              return Column(
                                children: [
                                  if (!layout.fullScreen) ...[
                                    _TopBar(compact: slim),
                                    const SizedBox(height: 10),
                                  ],
                                  Expanded(
                                    // Two fingers: volume and next / previous.
                                    child: Listener(
                                      behavior: HitTestBehavior.translucent,
                                      onPointerDown: (e) => _twoFingers.down(
                                        e.pointer,
                                        e.position,
                                      ),
                                      onPointerMove: (e) =>
                                          TwoFingerActions.volume(
                                            _twoFingers.move(
                                              e.pointer,
                                              e.position,
                                            ),
                                          ),
                                      onPointerUp: (e) =>
                                          TwoFingerActions.track(
                                            _twoFingers.up(e.pointer),
                                          ),
                                      onPointerCancel: (e) =>
                                          _twoFingers.up(e.pointer),
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onVerticalDragEnd: (d) {
                                          final v = d.primaryVelocity ?? 0;
                                          if (v.abs() < 500 ||
                                              _twoFingers.used) {
                                            return;
                                          }
                                          runGesture(
                                            context,
                                            v < 0 ? Swipe.up : Swipe.down,
                                          );
                                        },
                                        onHorizontalDragEnd: (d) {
                                          final v = d.primaryVelocity ?? 0;
                                          if (v.abs() < 500 ||
                                              _twoFingers.used) {
                                            return;
                                          }
                                          runGesture(
                                            context,
                                            v < 0 ? Swipe.left : Swipe.right,
                                          );
                                        },
                                        child: Stack(
                                          children: [
                                            Positioned.fill(
                                              child: AnimatedSwitcher(
                                                duration: const Duration(
                                                  milliseconds: 400,
                                                ),
                                                child: switch (layout) {
                                                  HomeLayout.classic =>
                                                    ClassicBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                  HomeLayout.halo => HaloBody(
                                                    key: key,
                                                    night: night,
                                                    pill: pill,
                                                  ),
                                                  HomeLayout.calm => CalmBody(
                                                    key: key,
                                                    night: night,
                                                  ),
                                                  HomeLayout.dashboard =>
                                                    DashboardBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                  HomeLayout.sport => SportBody(
                                                    key: key,
                                                    night: night,
                                                  ),
                                                  HomeLayout.widgets =>
                                                    WidgetsBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.minimal =>
                                                    MinimalBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                  HomeLayout.carMap =>
                                                    CarBesideMapBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.parked =>
                                                    ParkedBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.sideRail =>
                                                    SideRailBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.ribbon =>
                                                    RibbonBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.appsHome =>
                                                    AppsHomeBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.mapFirst =>
                                                    MapFirstBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.showroom =>
                                                    ShowroomBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.twinDials =>
                                                    TwinDialsBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.glassTrio =>
                                                    GlassTrioBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.youtube =>
                                                    YoutubeBody(
                                                      key: key,
                                                      night: night,
                                                    ),
                                                  HomeLayout.cockpit =>
                                                    CockpitBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                  HomeLayout.neon => NeonBody(
                                                    key: key,
                                                    night: night,
                                                    pill: pill,
                                                  ),
                                                  HomeLayout.skyline =>
                                                    SkylineBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                  HomeLayout.sideDock =>
                                                    SideDockBody(
                                                      key: key,
                                                      night: night,
                                                      pill: pill,
                                                    ),
                                                },
                                              ),
                                            ),
                                            Positioned(
                                              right: layout.fullScreen ? 18 : 0,
                                              bottom: layout.fullScreen
                                                  ? 100
                                                  : 0,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  const _UpdatePill(),
                                                  if (!layout.fullScreen)
                                                    const _SetupPill(),
                                                ],
                                              ),
                                            ),
                                            Positioned(
                                              top: layout.fullScreen ? 56 : 0,
                                              left: 0,
                                              right: 0,
                                              child: const Column(
                                                children: [
                                                  CarAlert(),
                                                  NoticeBanner(),
                                                ],
                                              ),
                                            ),
                                            Positioned(
                                              // Beside the dock that stands there.
                                              left:
                                                  layout == HomeLayout.sideDock
                                                  ? MediaQuery.sizeOf(
                                                          context,
                                                        ).width *
                                                        0.125
                                                  : 0,
                                              bottom: layout.fullScreen
                                                  ? 100
                                                  : 0,
                                              child: const MessagePopup(),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Side rail has its own dock standing on the right;
                                  // Apps home and Parked show the dock's apps as a grid.
                                  if (!layout.fullScreen &&
                                      layout != HomeLayout.sideRail &&
                                      layout != HomeLayout.appsHome &&
                                      layout != HomeLayout.parked) ...[
                                    const SizedBox(height: 10),
                                    layout == HomeLayout.calm
                                        ? const HaloDock()
                                        : const ClassicDock(),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      );
                      // Upright screens: the layout across the top, and a
                      // panel with the map, music and weather below it.
                      return LayoutBuilder(
                        builder: (context, box) => PortraitHome.fits(box)
                            ? PortraitHome(
                                layout: layout,
                                night: night,
                                child: home,
                              )
                            : home,
                      );
                    },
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

/// "Finish setup · N left" reminder until every setup step is done.
class _SetupPill extends StatelessWidget {
  const _SetupPill({this.color});

  /// Instead of the accent colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final status = SetupStatus.instance;
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([status, s]),
      builder: (context, _) {
        if (status.allDone || s.setupPillHidden) return const SizedBox();
        return Material(
          color: color ?? accent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          elevation: 6,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => SetupScreen.open(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                  child: Text(
                    'Finish setup  ·  ${status.remaining} left',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 24, color: Colors.white38),
              IconButton(
                color: Colors.white,
                tooltip: 'Hide',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => s.setupPillHidden = true,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "Update to 1.0.6  ✕" while a newer version waits. Tap to download and
/// install it; ✕ hides it until a newer one comes out. Hidden while driving,
/// and back once the car has stood still for [_parkedAfter].
class _UpdatePill extends StatefulWidget {
  const _UpdatePill();

  @override
  State<_UpdatePill> createState() => _UpdatePillState();
}

class _UpdatePillState extends State<_UpdatePill> {
  /// Long enough that a red light doesn't bring it back.
  static const _parkedAfter = Duration(seconds: 30);

  final _drive = DriveTracker.instance;
  late bool _parked = _drive.speedKmh < 3;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _drive.addListener(_onDrive);
  }

  @override
  void dispose() {
    _drive.removeListener(_onDrive);
    _wait?.cancel();
    super.dispose();
  }

  void _onDrive() {
    if (_drive.speedKmh >= 3) {
      _wait?.cancel();
      _wait = null;
      if (_parked) setState(() => _parked = false);
    } else if (!_parked && _wait == null) {
      _wait = Timer(_parkedAfter, () {
        _wait = null;
        if (mounted) setState(() => _parked = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([UpdateWatch.available, s]),
      builder: (context, _) {
        final u = UpdateWatch.available.value;
        if (!_parked || u == null || u.build <= s.updatePillHiddenBuild) {
          return const SizedBox();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: const Color(0xFFFF7A1A),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            elevation: 6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: UpdateWatch.openInstall,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 12, 14, 12),
                    child: Text(
                      'Update to ${u.versionName}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 24, color: Colors.white38),
                IconButton(
                  color: Colors.white,
                  tooltip: 'Not now',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => s.updatePillHiddenBuild = u.build,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One side of the top bar: its share of the width, shrunk to fit.
class _Side extends StatelessWidget {
  const _Side({required this.alignment, required this.child});

  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => Expanded(
    child: FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child),
  );
}

class _TopBar extends StatefulWidget {
  const _TopBar({this.compact = false});

  final bool compact;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String get _greeting {
    final h = _now.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 17) return 'Good afternoon';
    if (h >= 17 && h < 22) return 'Good evening';
    return 'Good night';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final s = AppSettings.instance;
    // Left and right take equal room, so the clock stays in the middle;
    // on a narrow screen they shrink instead of running under the clock.
    return SizedBox(
      height: 64,
      child: Row(
        spacing: 16,
        children: [
          // Left: home button + greeting
          _Side(
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton.filledTonal(
                  iconSize: 26,
                  icon: const Icon(Icons.home_rounded),
                  onPressed: () => showSettingsSheet(context),
                ),
                const SizedBox(width: 12),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppSettings.instance.userName.isEmpty
                          ? _greeting
                          : '$_greeting, ${AppSettings.instance.userName}',
                      style: t.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      DateFormat('EEEE, d MMMM').format(_now),
                      style: t.bodyMedium?.copyWith(color: muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Centre: big clock
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                DateFormat('h:mm').format(_now),
                style: (widget.compact ? t.headlineLarge : t.displayMedium)
                    ?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(width: 6),
              Text(
                DateFormat('a').format(_now),
                style: t.titleMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          // Right: radio, search, theme pill
          _Side(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _RoundButton(
                  icon: Icons.videocam_outlined,
                  tooltip: 'Reverse camera',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const CameraScreen(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.mic_none_rounded,
                  tooltip: 'Voice command',
                  onTap: () => Voice.listen(context),
                ),
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.radio_outlined,
                  tooltip: 'Radio',
                  onTap: () {
                    final pkg = AppSettings.instance.dockApp('radio');
                    if (pkg != null) {
                      activeDockSlot.value = 'radio';
                      NativeBridge.launch(pkg);
                    }
                  },
                ),
                if (s.volumeButton) ...[
                  const SizedBox(width: 10),
                  IconButton.outlined(
                    tooltip: 'Volume · hold to mute',
                    style: IconButton.styleFrom(
                      fixedSize: const Size(56, 56),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    icon: const VolumeRing(size: 30),
                    onPressed: VolumeControl.show,
                    onLongPress: VolumeControl.toggleMute,
                  ),
                ],
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.vertical_split_outlined,
                  tooltip: 'Split screen',
                  onTap: () => openSplitScreen(ScaffoldMessenger.of(context)),
                ),
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.search_rounded,
                  tooltip: 'Search apps',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AppsScreen(search: true),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ListenableBuilder(
                  listenable: s,
                  builder: (_, _) => ActionChip(
                    shape: const StadiumBorder(),
                    avatar: Icon(switch (s.theme) {
                      ThemeChoice.auto => Icons.brightness_auto,
                      ThemeChoice.day => Icons.light_mode,
                      ThemeChoice.night => Icons.dark_mode,
                      ThemeChoice.followCar => Icons.directions_car_rounded,
                    }, color: accent),
                    label: Text(switch (s.theme) {
                      ThemeChoice.auto => 'Auto',
                      ThemeChoice.day => 'Day',
                      ThemeChoice.night => 'Night',
                      ThemeChoice.followCar => 'Follow car',
                    }),
                    // Cycle Auto → Day → Night → Follow car
                    onPressed: () => s.theme =
                        ThemeChoice.values[(s.theme.index + 1) %
                            ThemeChoice.values.length],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    iconSize: 26,
    tooltip: tooltip,
    style: IconButton.styleFrom(
      fixedSize: const Size(56, 56),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    icon: Icon(icon),
    onPressed: onTap,
  );
}

/// Runs what the user chose for a swipe on the home screen.
Future<void> runGesture(BuildContext context, Swipe swipe) async {
  final s = AppSettings.instance;
  final layouts = s.layouts;
  final at = layouts.indexOf(s.layout);
  void open(Widget w) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));
  switch (s.gesture(swipe)) {
    case GestureAction.none:
      break;
    case GestureAction.apps:
      open(const AppsScreen());
    case GestureAction.settings:
      open(const SettingsScreen());
    case GestureAction.media:
      open(const MediaScreen());
    case GestureAction.nav:
      final pkg = s.dockApp('nav');
      if (pkg != null) NativeBridge.launch(pkg);
    case GestureAction.split:
      final l = s.splitLeft, r = s.splitRight;
      if (l != null && r != null) Extra.launchSplit(l, r);
    case GestureAction.quick:
      showQuickPanel(context);
    case GestureAction.voice:
      Voice.listen(context);
    case GestureAction.phone:
      final pkg = s.dockApp('phone');
      pkg == null ? open(const PhoneScreen()) : NativeBridge.launch(pkg);
    case GestureAction.camera:
      open(const CameraScreen());
    case GestureAction.childLock:
      ChildLock.instance.lock();
    case GestureAction.nextLayout:
      s.layout = layouts[(at + 1) % layouts.length];
    case GestureAction.prevLayout:
      s.layout = layouts[(at - 1 + layouts.length) % layouts.length];
  }
}
