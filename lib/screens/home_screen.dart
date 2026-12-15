import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'camera_screen.dart';
import 'package:intl/intl.dart';

import '../services/drive_tracker.dart';
import '../services/extra_bridge.dart';
import '../services/floating_speed.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/voice.dart';
import '../services/setup_status.dart';
import '../widgets/dash_card.dart';
import '../widgets/dock.dart';
import '../widgets/door_status.dart';
import '../widgets/message_popup.dart';
import '../widgets/notice_banner.dart';
import '../widgets/snowfall.dart';
import '../widgets/home_cards.dart';
import 'apps_screen.dart';
import 'halo_layout.dart';
import 'more_layouts.dart';
import 'new_layouts.dart';
import 'premium_layouts.dart';
import 'media_screen.dart';
import 'phone_screen.dart';
import 'quick_panel.dart';
import 'settings_screen.dart';
import 'widgets_layout.dart';
import 'home_car.dart';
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
  Timer? _idle;
  DateTime _lastTouch = DateTime.now();

  /// Opens the clock screensaver after the chosen idle time while parked.
  void _checkIdle() {
    final mins = AppSettings.instance.screensaverMinutes;
    if (mins <= 0 || !mounted) return;
    final idle = DateTime.now().difference(_lastTouch);
    final route = ModalRoute.of(context);
    if (idle >= Duration(minutes: mins) &&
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
    return PopScope(
      canPop: false, // a launcher never closes on Back
      child: Listener(
        onPointerDown: (_) => _lastTouch = DateTime.now(),
        child: Scaffold(
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(
              image: AppSettings.instance.wallpaperPath == null
                  ? null
                  : DecorationImage(
                      image: FileImage(
                        File(AppSettings.instance.wallpaperPath!),
                      ),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(
                          alpha: AppSettings.instance.wallpaperDim,
                        ),
                        BlendMode.darken,
                      ),
                    ),
              gradient: AppSettings.instance.wallpaperPath != null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: switch ((
                        night,
                        AppSettings.instance.christmasOn,
                      )) {
                        // Christmas: deep pine at night, frosty by day.
                        (true, true) => const [
                          Color(0xFF0A1A14),
                          Color(0xFF12261D),
                          Color(0xFF07100C),
                        ],
                        (false, true) => const [
                          Color(0xFFF4F7F5),
                          Color(0xFFE2ECE6),
                          Color(0xFFCADBD1),
                        ],
                        (true, false) => const [
                          Color(0xFF0B0F17),
                          Color(0xFF151B26),
                          Color(0xFF07090D),
                        ],
                        (false, false) => const [
                          Color(0xFFF3F5F8),
                          Color(0xFFE3E7EE),
                          Color(0xFFC9CFD9),
                        ],
                      },
                    ),
            ),
            child: Stack(
              children: [
                // Behind the cards, so the snow never hides what's on them.
                if (AppSettings.instance.christmasOn &&
                    AppSettings.instance.christmasSnow)
                  Positioned.fill(child: Snowfall(night: night)),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                    child: ListenableBuilder(
                      listenable: AppSettings.instance,
                      builder: (context, _) {
                        final layout = AppSettings.instance.layout;
                        // Layouts with a big centre piece use the slimmer clock and
                        // the dock with the music player built in.
                        final slim =
                            layout == HomeLayout.halo ||
                            layout == HomeLayout.calm ||
                            layout == HomeLayout.sport ||
                            layout == HomeLayout.minimal;
                        final key = ValueKey(layout);
                        return Column(
                          children: [
                            _TopBar(compact: slim),
                            const SizedBox(height: 10),
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onVerticalDragEnd: (d) {
                                  final v = d.primaryVelocity ?? 0;
                                  if (v.abs() < 500) return;
                                  runGesture(
                                    context,
                                    v < 0 ? Swipe.up : Swipe.down,
                                  );
                                },
                                onHorizontalDragEnd: (d) {
                                  final v = d.primaryVelocity ?? 0;
                                  if (v.abs() < 500) return;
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
                                          HomeLayout.classic => _ClassicBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.halo => HaloBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.calm => CalmBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.dashboard => DashboardBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.sport => SportBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.widgets => WidgetsBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.minimal => MinimalBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.carousel => CarouselBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.carMap => CarBesideMapBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.parked => ParkedBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.sideRail => SideRailBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.ribbon => RibbonBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.appsHome => AppsHomeBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.mapFirst => MapFirstBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.showroom => ShowroomBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.twinDials => TwinDialsBody(
                                            key: key,
                                            night: night,
                                          ),
                                          HomeLayout.cityLights =>
                                            CityLightsBody(
                                              key: key,
                                              night: night,
                                            ),
                                          HomeLayout.glassTrio => GlassTrioBody(
                                            key: key,
                                            night: night,
                                          ),
                                        },
                                      ),
                                    ),
                                    const Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: _SetupPill(),
                                    ),
                                    const Positioned(
                                      top: 0,
                                      left: 0,
                                      right: 0,
                                      child: Column(
                                        children: [CarAlert(), NoticeBanner()],
                                      ),
                                    ),
                                    const Positioned(
                                      left: 0,
                                      bottom: 0,
                                      child: MessagePopup(),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Side rail has its own dock standing on the right;
                            // Apps home and Parked show the dock's apps as a grid.
                            if (layout != HomeLayout.sideRail &&
                                layout != HomeLayout.appsHome &&
                                layout != HomeLayout.parked) ...[
                              const SizedBox(height: 10),
                              layout == HomeLayout.halo ||
                                      layout == HomeLayout.calm ||
                                      layout == HomeLayout.minimal
                                  ? const HaloDock()
                                  : const ClassicDock(),
                            ],
                          ],
                        );
                      },
                    ),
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
  const _SetupPill();

  @override
  Widget build(BuildContext context) {
    final status = SetupStatus.instance;
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([status, s]),
      builder: (context, _) {
        if (status.allDone || s.setupPillHidden) return const SizedBox();
        return Material(
          color: accent,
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

class _ClassicBody extends StatelessWidget {
  const _ClassicBody({super.key, required this.night});

  final bool night;

  /// Speed on the left, the car big in the middle, music and weather /
  /// next turn stacked on the right.
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Expanded(flex: 3, child: SpeedCard()),
      const SizedBox(width: 10),
      Expanded(
        flex: 7,
        child: HomeCar(night: night, alignment: Alignment.center),
      ),
      const SizedBox(width: 10),
      const Expanded(
        flex: 3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: MusicCard(compact: true)),
            SizedBox(height: 12),
            SideCard(),
          ],
        ),
      ),
    ],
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
    return SizedBox(
      height: 64,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Left: home button + greeting
          Align(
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
          Align(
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
                const SizedBox(width: 10),
                _RoundButton(
                  icon: Icons.vertical_split_outlined,
                  tooltip: 'Split screen',
                  onTap: () async {
                    final l = s.splitLeft, r = s.splitRight;
                    final ok =
                        l != null &&
                        r != null &&
                        !l.startsWith('builtin:') &&
                        !r.startsWith('builtin:') &&
                        await Extra.launchSplit(l, r);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Choose two installed apps for split screen in '
                            'Settings → Driving',
                          ),
                        ),
                      );
                    }
                  },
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
  final layouts = HomeLayout.values;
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
    case GestureAction.nextLayout:
      s.layout = layouts[(s.layout.index + 1) % layouts.length];
    case GestureAction.prevLayout:
      s.layout =
          layouts[(s.layout.index - 1 + layouts.length) % layouts.length];
  }
}
