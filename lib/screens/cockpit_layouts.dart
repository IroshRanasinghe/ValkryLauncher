// Cockpit and Neon: two full-screen home layouts, and the top bar, dock,
// panels and colours every home layout on offer is built from. The other four
// are in cockpit_family.dart.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';

import '../services/car_start.dart';
import '../services/drive_tracker.dart';
import '../services/extra_bridge.dart';
import '../services/more_bridge.dart';
import '../services/native_bridge.dart';
import '../services/nearby.dart';
import '../services/place_names.dart';
import '../services/settings.dart';
import '../services/volume.dart';
import '../widgets/volume_popup.dart';
import '../services/units.dart';
import '../services/voice.dart';
import '../services/weather_service.dart';
import '../widgets/car_status_strip.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart' show alertRed;
import '../widgets/dock.dart';
import '../widgets/home_cards.dart';
import '../widgets/live_map.dart';
import '../widgets/place_search.dart';
import '../widgets/song_art.dart';
import '../widgets/sound_bars.dart' show SoundPainter;
import '../widgets/street_map.dart';
import 'apps_screen.dart';
import 'camera_screen.dart';
import 'expressways_screen.dart';
import 'more_layouts.dart';
import 'nearby_screen.dart';
import 'quick_panel.dart';
import 'settings_screen.dart';
import 'settings_sheet.dart';
import 'start_splash.dart' show greetingFor;
import 'trip_computer.dart';

part 'cockpit_family.dart';
part 'side_dock_layout.dart';
part 'skyline_layout.dart';

/// The colours of the home layouts: one plain background, light by day and
/// dark at night, with neutral panels and one accent colour.
class CockpitLook {
  CockpitLook._(this.neon, this.night, this.accent);

  /// [layout]'s look in the accent colour chosen in settings. While none has
  /// been chosen Neon is purple, Skyline and Side dock orange
  /// and the others are blue.
  factory CockpitLook.of(HomeLayout layout, {bool night = true}) {
    final s = AppSettings.instance;
    final neon = layout == HomeLayout.neon;
    final accent = !s.accentChosen
        ? switch (layout) {
            HomeLayout.neon => purple,
            HomeLayout.skyline || HomeLayout.sideDock => orange,
            _ => blue,
          }
        : _visible(s.accentColor, night);
    // Kept, so the map isn't drawn again for the same colours.
    return _made[(neon, night)] = switch (_made[(neon, night)]) {
      final old? when old.accent == accent => old,
      _ => CockpitLook._(neon, night, accent),
    };
  }

  static final _made = <(bool, bool), CockpitLook>{};

  static const blue = Color(0xFF2F95FF), purple = Color(0xFFAB47FF);
  static const orange = Color(0xFFEB8740);

  static const nightBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0B0F17), Color(0xFF151B26), Color(0xFF07090D)],
  );
  static const dayBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF3F5F8), Color(0xFFE3E7EE), Color(0xFFC9CFD9)],
  );

  /// Dark car paint would not show at night, nor pale paint by day.
  static Color _visible(Color c, bool night) {
    final h = HSLColor.fromColor(c);
    if (night) return h.lightness >= 0.4 ? c : h.withLightness(0.5).toColor();
    return h.lightness <= 0.6 ? c : h.withLightness(0.45).toColor();
  }

  final bool neon, night;
  final Color accent;

  LinearGradient get background => night ? nightBackground : dayBackground;

  /// Text and icons, and the quieter ones.
  Color get ink => night ? _white : const Color(0xFF171C1F);
  Color get soft => night ? const Color(0xFFB4BACA) : const Color(0xFF4A5560);
  Color get line => ink.withValues(alpha: 0.24);
  Color get off => ink.withValues(alpha: 0.3);

  late final Color accentDark = Color.lerp(accent, Colors.black, 0.36)!;

  List<Color> get card => night
      ? const [Color(0xFF1D2431), Color(0xFF131822)]
      : const [Color(0xFFFFFFFF), Color(0xFFF6F8FA)];
  Color get edge => night ? const Color(0x26FFFFFF) : const Color(0x1A000000);

  late final StreetMapColors map = night
      ? StreetMapColors(
          land: const Color(0xFF131923),
          green: const Color(0xFF17261F),
          water: const Color(0xFF12304D),
          main: Color.lerp(const Color(0xFF131923), accent, 0.75)!,
          road: const Color(0xFF6A7588),
          street: const Color(0xFF364152),
          small: const Color(0xFF262F3D),
          rail: const Color(0xFF3B4658),
          label: const Color(0xFFDDE2EC),
        )
      : StreetMapColors(
          land: const Color(0xFFDDE2EA),
          green: const Color(0xFFC6DDC9),
          water: const Color(0xFFA6CBE9),
          main: Color.lerp(_white, accent, 0.65)!,
          road: const Color(0xFFFFFFFF),
          street: const Color(0xFFF4F6F9),
          small: const Color(0xFFEBEEF3),
          rail: const Color(0xFFB7BFCB),
          label: const Color(0xFF38414D),
        );

  /// A shade of the original blue, turned towards the accent: as light as it
  /// was, and greyer when the accent is.
  Color tint(Color c) {
    final a = HSLColor.fromColor(blue), b = HSLColor.fromColor(accent);
    final h = HSLColor.fromColor(c);
    return h
        .withHue((h.hue + b.hue - a.hue) % 360)
        .withSaturation(h.saturation * math.min(1, b.saturation / a.saturation))
        .toColor();
  }

  BoxDecoration panel(double radius) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: card,
    ),
    border: Border.all(color: edge),
  );
}

const _white = Colors.white;

TextStyle _text(double size, [FontWeight weight = FontWeight.w400, Color? c]) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      // Without one, the ink of the look.
      color: c,
      height: 1.15,
    );

void _open(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

// ---------------------------------------------------------------------------
// The screens
// ---------------------------------------------------------------------------

/// Speed and the car on the left, music and weather on the right, and a map
/// behind everything.
class CockpitBody extends StatelessWidget {
  const CockpitBody({super.key, required this.night, this.pill});

  final bool night;

  /// The "Finish setup" reminder.
  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Canvas(
    look: CockpitLook.of(HomeLayout.cockpit, night: night),
    builder: (context, w, h) {
      // On taller screens the map grows and the rest stays in the middle.
      final y = (h - _Canvas.height) / 2;
      return Stack(
        children: [
          Positioned(
            left: 250,
            right: 0,
            top: 52,
            height: h - 146,
            child: const _FadedMap(),
          ),
          const Positioned(left: 0, right: 0, top: 0, child: _TopBar()),
          // As wide as the column; the car stands in the gap below the number.
          Positioned(
            left: 0,
            width: 308,
            top: y + 50,
            child: const FittedBox(child: _Dial(signBeside: true)),
          ),
          Positioned(
            left: 44,
            width: 220,
            top: y + 245,
            child: const FittedBox(child: _CarOnFloor()),
          ),
          Positioned(
            left: 27,
            top: y + 335,
            width: 254,
            child: const _DriveStats(),
          ),
          Positioned(
            left: 312,
            width: math.min(w - 312 - 306, 420),
            top: y + 77,
            height: 63,
            child: const _WhereTo(),
          ),
          Positioned(
            right: 25,
            width: 265,
            top: y + 77,
            height: 163,
            child: const _MusicPanel(),
          ),
          Positioned(
            right: 25,
            width: 265,
            top: y + 252,
            height: 122,
            child: const _WeatherPanel(hours: true),
          ),
          if (pill != null)
            Positioned(
              left: 312,
              top: y + 344,
              height: 30,
              child: FittedBox(child: pill),
            ),
          Positioned(
            left: 25,
            right: 25,
            top: h - 95,
            height: 74,
            child: const _Dock(),
          ),
        ],
      );
    },
  );
}

/// The car with quick places, a big music player, and speed, weather and
/// map cards.
class NeonBody extends StatelessWidget {
  const NeonBody({super.key, required this.night, this.pill});

  final bool night;

  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Canvas(
    look: CockpitLook.of(HomeLayout.neon, night: night),
    builder: (context, w, _) => Column(
      children: [
        const _TopBar(),
        const SizedBox(height: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 25),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(flex: 291, child: _CarCard()),
                const SizedBox(width: 13),
                const Expanded(flex: 346, child: _PlayerCard()),
                const SizedBox(width: 14),
                Expanded(
                  flex: 318,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 102, child: _SpeedTripCard()),
                      const SizedBox(height: 10),
                      const SizedBox(height: 50, child: _WeatherPanel()),
                      const SizedBox(height: 10),
                      Expanded(
                        child: _MapBox(
                          pill: pill == null
                              ? null
                              : SizedBox(
                                  height: 30,
                                  child: FittedBox(child: pill),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 25),
          child: SizedBox(height: 68, child: _Dock()),
        ),
        const SizedBox(height: 20),
      ],
    ),
  );
}

/// The screens are drawn on a 480-high sheet that is scaled to the display,
/// so they look the same on every head unit. Wider screens get a wider
/// sheet; on squarer ones it grows taller instead.
class _Canvas extends StatelessWidget {
  const _Canvas({required this.look, required this.builder});

  final CockpitLook look;
  final Widget Function(BuildContext context, double width, double height)
  builder;

  static const height = 480.0, _minWidth = 900.0;

  @override
  Widget build(BuildContext context) => _Look(
    look: look,
    child: Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: look.accent,
          brightness: look.night ? Brightness.dark : Brightness.light,
          primary: look.accent,
          onSurface: look.ink,
        ),
        iconTheme: IconThemeData(color: look.ink),
      ),
      child: MediaQuery.withNoTextScaling(
        child: LayoutBuilder(
          builder: (context, box) {
            final shape = box.maxWidth / box.maxHeight;
            final w = math.max(height * shape, _minWidth);
            return SizedBox.expand(
              child: FittedBox(
                child: SizedBox(
                  width: w,
                  height: w / shape,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Builder(
                      builder: (context) => builder(context, w, w / shape),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _Look extends InheritedWidget {
  const _Look({required this.look, required super.child});

  final CockpitLook look;

  static CockpitLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Look>()!.look;

  static bool isNeon(BuildContext context) => of(context).neon;

  @override
  bool updateShouldNotify(_Look old) => old.look != look;
}

/// A rounded panel that can be tapped.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.onTap,
    this.radius = 16,
    this.decoration,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Decoration? decoration;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: decoration ?? _Look.of(context).panel(radius),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Top bar
// ---------------------------------------------------------------------------

class _TopBar extends StatefulWidget {
  const _TopBar({this.clock = true});

  /// Shows the time in the middle.
  final bool clock;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> with WidgetsBindingObserver {
  late final Timer _clock, _radios;
  DateTime _now = DateTime.now();
  Map<String, dynamic> _state = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(
      const Duration(seconds: 5),
      (_) => setState(() => _now = DateTime.now()),
    );
    _radios = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
    _refresh();
  }

  Future<void> _refresh() async {
    final s = await More.quickState();
    if (mounted) setState(() => _state = s);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.cancel();
    _radios.cancel();
    super.dispose();
  }

  Future<void> _toggle(Future<bool> Function() change) async {
    await change();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    return SizedBox(
      height: 52,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _GlowLine(color: look.accent),
              ),
              Positioned(
                left: 32,
                top: 0,
                bottom: 2,
                // Up to the clock.
                width: w / 2 - 105,
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: const _Logo(),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: look.line,
                    ),
                    Expanded(child: _Greeting(now: _now)),
                  ],
                ),
              ),
              if (widget.clock)
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        DateFormat('h:mm').format(_now),
                        style: _text(31, FontWeight.w500),
                      ),
                      const SizedBox(width: 5),
                      Text(DateFormat('a').format(_now), style: _text(13)),
                    ],
                  ),
                ),
              Positioned(
                right: 14,
                top: 0,
                bottom: 2,
                // Clear of the clock, however many buttons there are.
                child: ListenableBuilder(
                  listenable: AppSettings.instance,
                  builder: (context, _) => _buttons(
                    context,
                    math.min(
                      w >= 1024 ? 40.0 : 34.0,
                      (w / 2 - 14 - (widget.clock ? 85 : 0)) /
                          (AppSettings.instance.volumeButton ? 12.4 : 11.4),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buttons(BuildContext context, double width) => Row(
    children: [
      _TopIcon(
        width: width,
        tooltip: 'Reverse camera',
        icon: Icons.videocam_outlined,
        onTap: () => _open(context, const CameraScreen()),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Voice command',
        icon: Icons.mic_none_rounded,
        onTap: () => Voice.listen(context),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Split screen',
        icon: Icons.vertical_split_outlined,
        onTap: () => openSplitScreen(ScaffoldMessenger.of(context)),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Search apps',
        icon: Icons.search_rounded,
        onTap: () => _open(context, const AppsScreen(search: true)),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Radio',
        icon: Icons.radio_outlined,
        onTap: () => DockButton.open(context, slotById('radio')),
      ),
      if (AppSettings.instance.volumeButton)
        _TopIcon(
          width: width,
          tooltip: 'Volume · hold to mute',
          onTap: VolumeControl.show,
          onLongPress: VolumeControl.toggleMute,
          child: const VolumeRing(size: 25),
        ),
      Container(width: 1, height: 22, color: _Look.of(context).line),
      _TopIcon(
        width: width,
        tooltip: 'Mobile signal',
        onTap: More.openInternet,
        child: CustomPaint(
          size: const Size(16, 13),
          painter: _SignalPainter(
            (_state['signal'] as int?) ?? -1,
            _Look.of(context),
          ),
        ),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Wi-Fi',
        icon: Icons.wifi_rounded,
        on: _state['wifi'] == true,
        onTap: () => _toggle(More.toggleWifi),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Bluetooth',
        icon: Icons.bluetooth_rounded,
        on: _state['bluetooth'] == true,
        onTap: () => _toggle(More.toggleBluetooth),
      ),
      _ThemeIcon(width: width),
      _TopIcon(
        width: width,
        tooltip: 'Quick settings',
        icon: Icons.tune_rounded,
        onTap: () => showQuickPanel(context),
      ),
      _TopIcon(
        width: width,
        tooltip: 'Settings',
        icon: Icons.settings_outlined,
        onTap: () => showSettingsSheet(context),
      ),
    ],
  );
}

/// "Good morning, Nimal" over the date. A tap opens the page with the name.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => showCarSheet(context),
    child: ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final name = AppSettings.instance.userName;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (line, style) in [
              (
                name.isEmpty ? greetingFor(now) : '${greetingFor(now)}, $name',
                _text(15, FontWeight.w600),
              ),
              (
                DateFormat('EEEE, d MMMM').format(now),
                _text(11.5, FontWeight.w400, _Look.of(context).soft),
              ),
            ])
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
          ],
        );
      },
    ),
  );
}

/// Auto, day, night or follow the car: each tap takes the next one and says
/// which, as the picture may not change right away.
class _ThemeIcon extends StatelessWidget {
  const _ThemeIcon({required this.width});

  final double width;

  static String _name(ThemeChoice t) => switch (t) {
    ThemeChoice.auto => 'Auto',
    ThemeChoice.day => 'Day',
    ThemeChoice.night => 'Night',
    ThemeChoice.followCar => 'Follow car',
  };

  static void _next(BuildContext context) {
    final s = AppSettings.instance;
    final next =
        ThemeChoice.values[(s.theme.index + 1) % ThemeChoice.values.length];
    s.theme = next;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Theme: ${_name(next)}'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => _TopIcon(
        width: width,
        tooltip: 'Theme: ${_name(s.theme)}',
        icon: switch (s.theme) {
          ThemeChoice.auto => Icons.brightness_auto_outlined,
          ThemeChoice.day => Icons.light_mode_outlined,
          ThemeChoice.night => Icons.dark_mode_outlined,
          ThemeChoice.followCar => Icons.directions_car_outlined,
        },
        onTap: () => _next(context),
      ),
    );
  }
}

class _TopIcon extends StatelessWidget {
  const _TopIcon({
    required this.tooltip,
    required this.onTap,
    this.onLongPress,
    this.icon,
    this.child,
    this.on = true,
    this.width = 40,
  });

  final double width;
  final String tooltip;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final IconData? icon;
  final Widget? child;
  final bool on;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkResponse(
      radius: 22,
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: width,
        height: 46,
        child: Center(
          child:
              child ??
              Icon(icon, size: 21, color: on ? null : _Look.of(context).off),
        ),
      ),
    ),
  );
}

/// The car's name in slanted letters of brushed metal.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final look = _Look.of(context);
    final name = s.carModelName.isNotEmpty ? s.carModelName : s.carBrand;
    final text = Text(
      (name.isEmpty ? 'My car' : name).toUpperCase(),
      style: TextStyle(
        fontSize: 27,
        height: 1,
        fontWeight: FontWeight.w800,
        fontStyle: FontStyle.italic,
        letterSpacing: 0.5,
        color: _white,
      ),
    );
    return GestureDetector(
      onTap: () => showCarSheet(context),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: ShaderMask(
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.1, 0.5, 0.55, 0.9],
            colors: look.night
                ? const [
                    Color(0xFFF4F5F7),
                    Color(0xFF9A9EA6),
                    Color(0xFFDADDE2),
                    Color(0xFF6C7078),
                  ]
                : const [
                    Color(0xFF5C626B),
                    Color(0xFF22262C),
                    Color(0xFF4A5059),
                    Color(0xFF15181C),
                  ],
          ).createShader(r),
          child: text,
        ),
      ),
    );
  }
}

/// A thin line of light that fades out at both ends.
class _GlowLine extends StatelessWidget {
  const _GlowLine({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final fade = [
      color.withValues(alpha: 0),
      color,
      color.withValues(alpha: 0),
    ];
    return Container(
      height: 1.4,
      margin: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: fade),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 10),
        ],
      ),
    );
  }
}

class _SignalPainter extends CustomPainter {
  _SignalPainter(this.level, this.look);

  final CockpitLook look;

  /// 0–4, or -1 without a SIM card.
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / 4;
    for (var i = 0; i < 4; i++) {
      final h = size.height * (0.28 + 0.24 * i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * step, size.height - h, step - 1, h),
          const Radius.circular(1),
        ),
        Paint()..color = i < level ? look.ink : look.off,
      );
    }
  }

  @override
  bool shouldRepaint(_SignalPainter old) =>
      old.level != level || old.look.night != look.night;
}

// ---------------------------------------------------------------------------
// Dock
// ---------------------------------------------------------------------------

class _Dock extends StatelessWidget {
  const _Dock({this.player = false});

  /// Puts the music player in the middle, instead of Video.
  final bool player;

  static const _slots = ['nav', 'music', 'phone', 'video', 'radio', 'connect'];

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    final neon = _Look.isNeon(context);
    final divider = neon
        ? Container(
            width: 1,
            height: 28,
            color: look.ink.withValues(alpha: 0.12),
          )
        : const SizedBox();
    return CustomPaint(
      foregroundPainter: _EdgeGlow(
        color: look.accent,
        radius: neon ? 22 : 37,
        top: neon,
      ),
      child: DecoratedBox(
        decoration: look.panel(neon ? 22 : 37),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: neon ? 32 : 28,
            vertical: neon ? 6 : 9,
          ),
          child: Row(
            children: [
              const Expanded(
                child: _DockItem(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  active: true,
                ),
              ),
              for (final slot in _slots.map(slotById))
                // No room for it beside the player.
                if (!(player && slot.id == 'connect')) ...[
                  if (slot.id != 'nav') divider,
                  if (player && slot.id == 'video')
                    const Expanded(
                      flex: 5,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: _PlayerBar(docked: true),
                      ),
                    )
                  else
                    Expanded(
                      child: _DockItem(
                        icon: slot.lineIcon,
                        glyph: slot.id == 'music' ? _Glyph.notes : null,
                        label: slot.label,
                        onTap: () => DockButton.open(context, slot),
                        onLongPress: () => DockButton.assign(context, slot),
                      ),
                    ),
                ],
              divider,
              Expanded(
                child: _DockItem(
                  glyph: _Glyph.grid,
                  label: 'Apps',
                  onTap: () => _open(context, const AppsScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.label,
    this.icon,
    this.glyph,
    this.active = false,
    this.onTap,
    this.onLongPress,
  });

  final IconData? icon;

  /// Drawn instead of [icon].
  final _Glyph? glyph;
  final String label;
  final bool active;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    final neon = _Look.isNeon(context);
    final radius = BorderRadius.circular(neon ? 10 : 16);
    final ink = active ? _white : look.ink;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: neon ? 1 : 2),
      child: DecoratedBox(
        decoration: !active
            ? const BoxDecoration()
            : BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: neon
                      ? [look.accent, look.accentDark]
                      : [
                          for (final c in const [
                            Color(0xFF4D88CC),
                            Color(0xFF2E62A4),
                            Color(0xFF1D59A0),
                            Color(0xFF2B7AD0),
                          ])
                            look.tint(c),
                        ],
                  stops: neon ? null : const [0, 0.5, 0.52, 1],
                ),
                border: Border.all(
                  color: Color.lerp(look.accent, _white, 0.35)!,
                ),
                boxShadow: [
                  BoxShadow(
                    color: look.accent.withValues(alpha: 0.35),
                    blurRadius: 10,
                  ),
                ],
              ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              glyph == null
                  ? Icon(icon, size: 24, color: ink)
                  : _GlyphIcon(glyph!, size: 24, color: ink),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(12, FontWeight.w400, ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Glyph { notes, grid, video, gauge }

/// Outline icons the icon font doesn't have: two joined notes, four tiles, a
/// round-cornered screen and an open dial.
class _GlyphIcon extends StatelessWidget {
  const _GlyphIcon(this.glyph, {required this.size, required this.color});

  final _Glyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(glyph, color),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case _Glyph.notes:
        canvas
          ..drawCircle(const Offset(6, 18), 2.8, p)
          ..drawCircle(const Offset(17.5, 16), 2.8, p)
          ..drawPath(
            Path()
              ..moveTo(8.8, 18)
              ..lineTo(8.8, 5.2)
              ..lineTo(20.3, 3.2)
              ..lineTo(20.3, 16),
            p,
          );
      case _Glyph.video:
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(1.5, 4, 21, 16),
              const Radius.circular(4.5),
            ),
            p,
          )
          ..drawPath(
            Path()
              ..moveTo(10, 9)
              ..lineTo(15, 12)
              ..lineTo(10, 15)
              ..close(),
            Paint()..color = color,
          );
      case _Glyph.gauge:
        canvas
          ..drawArc(
            const Rect.fromLTWH(2, 4, 20, 20),
            165 * math.pi / 180,
            210 * math.pi / 180,
            false,
            p,
          )
          ..drawLine(const Offset(11.5, 14.5), const Offset(16, 9.5), p);
      case _Glyph.grid:
        for (final x in const [3.2, 13.6]) {
          for (final y in const [3.2, 13.6]) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, 7.2, 7.2),
                const Radius.circular(2.2),
              ),
              p,
            );
          }
        }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

/// Light along the top or bottom edge of a panel, fading down its sides.
class _EdgeGlow extends CustomPainter {
  _EdgeGlow({required this.color, required this.radius, required this.top});

  final Color color;
  final double radius;
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      r.deflate(0.5),
      Radius.circular(radius),
    );
    Paint edge(double width, double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: top ? Alignment.topCenter : Alignment.bottomCenter,
        end: top ? Alignment.bottomCenter : Alignment.topCenter,
        stops: top ? const [0, 0.12, 1] : const [0, 0.03, 0.06],
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.45),
          color.withValues(alpha: top ? alpha * 0.12 : 0),
        ],
      ).createShader(r);
    canvas
      ..drawRRect(
        shape,
        edge(5, 0.6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawRRect(shape, edge(1.3, 1));
  }

  @override
  bool shouldRepaint(_EdgeGlow old) =>
      old.color != color || old.radius != radius || old.top != top;
}

// ---------------------------------------------------------------------------
// Cockpit: speed, car and drive
// ---------------------------------------------------------------------------

class _Dial extends StatelessWidget {
  const _Dial({this.signBeside = false});

  /// Puts the speed limit in the gap of the dial instead of by the number.
  final bool signBeside;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context, const TripComputerScreen()),
      child: SizedBox(
        width: 258,
        height: 230,
        child: ListenableBuilder(
          listenable: drive,
          builder: (context, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: drive.shownKmh),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, speed, _) => CustomPaint(
              painter: _DialPainter(
                part: Units.show(speed) / Units.dialMax(240),
                color: drive.overLimit ? alertRed : _Look.of(context).accent,
                night: _Look.of(context).night,
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 73,
                    child: Column(
                      children: [
                        Text(
                          Units.speedNumber(speed),
                          style: _text(
                            62,
                            FontWeight.w700,
                            drive.overLimit ? alertRed : null,
                          ).copyWith(height: 1.1),
                        ),
                        const _SpeedUnit(size: 16),
                      ],
                    ),
                  ),
                  if (drive.activeLimit > 0)
                    Positioned(
                      right: signBeside ? 13 : 52,
                      top: signBeside ? 159 : 60,
                      child: Transform.scale(
                        scale: signBeside ? 0.85 : 0.8,
                        child: LimitSign(
                          limit: drive.activeLimit,
                          active: drive.overLimit,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.part, required this.color, this.night = true});

  final bool night;

  /// How far round the needle is, 0–1.
  final double part;
  final Color color;

  static const _start = 139 * math.pi / 180, _sweep = 262 * math.pi / 180;
  static const _ticks = 60;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, 115);
    const radius = 107.0;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: radius),
      _start,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x8066779A),
    );
    for (var i = 0; i <= _ticks; i++) {
      final big = i % 5 == 0;
      final lit = part > 0 && i / _ticks <= part;
      final a = _start + _sweep * i / _ticks;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * 101,
        c + dir * (big ? 82 : 89.5),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = big ? 2.4 : 1.7
          ..color = lit
              ? color
              : big
              ? Color(night ? 0xFF8B97B0 : 0xFF66728A)
              : Color(night ? 0xFF4A566E : 0xFFA9B2C2),
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.part != part || old.color != color || old.night != night;
}

/// The user's car, or a button to choose one.
class _Car extends StatelessWidget {
  const _Car({this.floor = false});

  /// Draws light on the floor under it.
  final bool floor;

  // Changed in Settings while the home screen stays underneath it.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: AppSettings.instance, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final s = AppSettings.instance;
    if (!s.hasCarPicture) {
      return Center(
        child: OutlinedButton.icon(
          onPressed: () => showCarSheet(context),
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: const Text('Add your car'),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => showCarSheet(context),
      child: FittedBox(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: 1000,
          child: CustomPaint(
            painter: floor ? _FloorPainter(_Look.of(context).accent) : null,
            child: CarStage(
              color: s.carColor,
              night: _Look.of(context).night,
              side: s.carSide,
              turn: s.carTurn,
              floorLight: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _CarOnFloor extends StatelessWidget {
  const _CarOnFloor();

  @override
  Widget build(BuildContext context) {
    final accent = _Look.of(context).accent;
    return SizedBox(
      width: 266,
      height: 102,
      child: Stack(
        children: [
          // The pool of light under the car.
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            height: 34,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomCenter,
                  radius: 3,
                  colors: [
                    accent.withValues(alpha: 0.35),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: _GlowLine(color: accent),
          ),
          const Positioned(
            left: 22,
            right: 22,
            top: 9,
            bottom: -9,
            child: _Car(),
          ),
        ],
      ),
    );
  }
}

String _driveTime() {
  final d = DriveTracker.instance.driveTime;
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  return '${d.inHours}:$m h';
}

class _DriveStats extends StatelessWidget {
  const _DriveStats();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final line = Container(width: 1, height: 24, color: _Look.of(context).line);
    return ListenableBuilder(
      listenable: drive,
      builder: (context, _) => Row(
        children: [
          _stat(
            context,
            'TRIP',
            Units.distance(drive.tripKm),
            const _RoadIcon(size: 11),
          ),
          line,
          _stat(
            context,
            'DRIVE',
            _driveTime(),
            _icon(context, Icons.access_time_rounded),
          ),
          line,
          _stat(
            context,
            'HEADING',
            drive.headingDeg == null ? '--' : drive.headingLabel,
            _icon(context, Icons.explore_outlined),
          ),
        ],
      ),
    );
  }

  Widget _icon(BuildContext context, IconData icon) =>
      Icon(icon, size: 12, color: _Look.of(context).accent);

  Widget _stat(BuildContext context, String name, String value, Widget icon) =>
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Row(
                children: [
                  icon,
                  const SizedBox(width: 4),
                  Text(
                    name,
                    style: _text(
                      9,
                      FontWeight.w500,
                      _Look.of(context).soft,
                    ).copyWith(letterSpacing: 0.5),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(value, style: _text(14.5, FontWeight.w500)),
            ],
          ),
        ),
      );
}

/// A road running into the distance.
class _RoadIcon extends StatelessWidget {
  const _RoadIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _RoadPainter(_Look.of(context).accent),
  );
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..color = color
      ..strokeWidth = w * 0.09
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(w * 0.28, h * 0.05), Offset(w * 0.06, h * 0.95), p)
      ..drawLine(Offset(w * 0.72, h * 0.05), Offset(w * 0.94, h * 0.95), p);
    for (final y in const [0.08, 0.42, 0.76]) {
      canvas.drawLine(Offset(w / 2, h * y), Offset(w / 2, h * (y + 0.14)), p);
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Map
// ---------------------------------------------------------------------------

/// The map with its edges fading into the background.
class _FadedMap extends StatelessWidget {
  const _FadedMap();

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    Widget fade(Alignment from, Alignment to, List<double> stops, Widget map) =>
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            begin: from,
            end: to,
            stops: stops,
            colors: const [
              Color(0x00000000),
              Color(0x66000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x66000000),
              Color(0x00000000),
            ],
          ).createShader(r),
          child: map,
        );
    return LayoutBuilder(
      builder: (context, box) {
        // The car sits in the open part, between the dial and the cards.
        final x = (box.maxWidth - 290) / 2 + 18;
        return fade(
          Alignment.centerLeft,
          Alignment.centerRight,
          const [0.02, 0.08, 0.2, 0.6, 0.7, 0.78],
          fade(
            Alignment.topCenter,
            Alignment.bottomCenter,
            const [0, 0.04, 0.16, 0.9, 0.98, 1],
            StreetMap(
              colors: look.map,
              accent: look.accent,
              car: Alignment(x / box.maxWidth * 2 - 1, 0.28),
              creditRight: 302,
            ),
          ),
        );
      },
    );
  }
}

class _MapBox extends StatelessWidget {
  const _MapBox({this.pill});

  final Widget? pill;

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    final radius = BorderRadius.circular(16);
    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: look.edge),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: StreetMap(
                colors: look.map,
                accent: look.accent,
                car: const Alignment(0, 0.25),
              ),
            ),
            if (pill != null) Positioned(left: 8, bottom: 8, child: pill!),
          ],
        ),
      ),
    );
  }
}

class _WhereTo extends StatelessWidget {
  const _WhereTo();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    Widget place(IconData icon, String label, VoidCallback onTap) => Expanded(
      flex: 3,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19),
            const SizedBox(height: 3),
            Text(label, style: _text(10.5)),
          ],
        ),
      ),
    );
    return _Panel(
      child: Row(
        children: [
          Expanded(
            flex: 8,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => searchPlace(context),
              child: Row(
                children: [
                  const SizedBox(width: 13),
                  const Icon(Icons.search_rounded, size: 25),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Where to?', style: _text(16, FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text(
                          'Search a place',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _text(
                            11,
                            FontWeight.w400,
                            _Look.of(context).soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 34, color: _Look.of(context).line),
          place(
            Icons.home_rounded,
            'Home',
            () => WhereToCard.goSaved(context, s.homeAddress),
          ),
          place(
            Icons.work_outline_rounded,
            'Work',
            () => WhereToCard.goSaved(context, s.workAddress),
          ),
          place(
            Icons.signpost_outlined,
            'Highway',
            () => _open(context, const ExpresswaysScreen()),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Weather (the next turn while navigating)
// ---------------------------------------------------------------------------

class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({this.hours = false});

  /// Adds a row with the next hours.
  final bool hours;

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) {
      final nav = snap.data;
      return nav?.active == true ? _turn(context, nav!) : _weather(context);
    },
  );

  Widget _turn(BuildContext context, NavInfo nav) {
    final neon = _Look.isNeon(context);
    final size = neon ? 34.0 : 52.0;
    return _Panel(
      onTap: nav.package == null
          ? null
          : () => NativeBridge.launch(nav.package!),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Container(
              width: size,
              height: size,
              padding: EdgeInsets.all(size * 0.14),
              decoration: BoxDecoration(
                color: _Look.of(context).accent,
                borderRadius: BorderRadius.circular(size * 0.24),
              ),
              child: nav.arrow != null
                  ? Image.memory(nav.arrow!, gaplessPlayback: true)
                  : Icon(
                      Icons.turn_right_rounded,
                      color: _white,
                      size: size * 0.66,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (line, style) in [
                    (nav.title, _text(neon ? 16 : 20, FontWeight.w700)),
                    (nav.text, _text(12)),
                    if (!neon && nav.sub.isNotEmpty)
                      (
                        nav.sub,
                        _text(10.5, FontWeight.w400, _Look.of(context).soft),
                      ),
                  ])
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _weather(BuildContext context) {
    final w = WeatherService.instance;
    final neon = _Look.isNeon(context);
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final (icon, label) = w.condition;
        // The outline cloud of the design; other weather keeps its own icon.
        final cloudy = w.code != null && w.code! >= 1 && w.code! <= 3;
        final temp = Text(
          w.temp == null ? '--°C' : '${w.temp!.round()}°C',
          style: _text(27, FontWeight.w500),
        );
        final text = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(13),
            ),
            if (w.place case final place?)
              Text(
                place,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(11, FontWeight.w400, _Look.of(context).soft),
              ),
          ],
        );
        final next = hours ? w.nextHours(4) : const <HourWeather>[];
        if (next.isNotEmpty) {
          return _Panel(
            onTap: () => _details(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(cloudy ? Icons.cloud_outlined : icon, size: 34),
                      const SizedBox(width: 13),
                      temp,
                      const SizedBox(width: 12),
                      Expanded(child: text),
                      const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      for (final h in next) Expanded(child: _hour(context, h)),
                    ],
                  ),
                ],
              ),
            ),
          );
        }
        return _Panel(
          onTap: () => _details(context),
          child: LayoutBuilder(
            builder: (context, box) {
              // The word for the weather goes first.
              final roomy = box.maxWidth >= 300;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(
                      cloudy ? Icons.cloud_outlined : icon,
                      size: neon ? 33 : 42,
                    ),
                    SizedBox(width: neon ? 15 : 17),
                    if (neon) ...[
                      temp,
                      Container(
                        width: 1,
                        height: 26,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: _Look.of(context).line,
                      ),
                      Expanded(child: text),
                      if (roomy && w.high != null && w.low != null)
                        Text(
                          '${w.high!.round()}° / ${w.low!.round()}°',
                          style: _text(
                            12.5,
                            FontWeight.w400,
                            _Look.of(context).soft,
                          ),
                        ),
                    ] else
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [temp, text],
                        ),
                      ),
                    const Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _hour(BuildContext context, HourWeather h) {
    final night = WeatherService.instance.isNightAt(h.at);
    final icon = h.code >= 1 && h.code <= 3
        ? Icons.cloud_outlined
        : WeatherService.describe(h.code, night: night).$1;
    return Column(
      children: [
        Text(
          DateFormat('h a').format(h.at),
          style: _text(10.5, FontWeight.w400, _Look.of(context).soft),
        ),
        const SizedBox(height: 3),
        Icon(icon, size: 15),
        const SizedBox(height: 2),
        Text('${h.temp.round()}°', style: _text(11.5, FontWeight.w500)),
      ],
    );
  }

  static void _details(BuildContext context) {
    final w = WeatherService.instance;
    final time = DateFormat('h:mm a');
    String deg(double? v) => v == null ? '--' : '${v.round()}°C';
    String at(DateTime? t) => t == null ? '--' : time.format(t);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('${deg(w.temp)} · ${w.condition.$2}'),
        content: Text(
          '${w.place == null ? '' : '${w.place}\n'}'
          'High ${deg(w.high)}   Low ${deg(w.low)}\n'
          'Sunrise ${at(w.sunrise)}   Sunset ${at(w.sunset)}',
          style: const TextStyle(height: 1.8),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Music
// ---------------------------------------------------------------------------

/// What to show for the song, and what a tap on it does.
(String, String, VoidCallback) _song(BuildContext context, NowPlaying np) {
  if (!np.access) {
    return (
      'Show song info here',
      'Tap to allow notification access',
      NativeBridge.openNotificationAccess,
    );
  }
  if (!np.active) {
    return (
      'Nothing playing',
      'Tap to open music',
      () => DockButton.open(context, slotById('music')),
    );
  }
  return (
    np.title.isEmpty ? 'Now playing' : np.title,
    np.artist,
    NativeBridge.openMediaApp,
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.np, required this.size});

  final NowPlaying np;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = _Look.of(context).accent;
    final radius = BorderRadius.circular(size * 0.15);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: accent.withValues(alpha: 0.35)),
        gradient: RadialGradient(
          radius: 0.9,
          colors: _Look.of(context).night
              ? [
                  Color.lerp(Colors.black, accent, 0.28)!,
                  Color.lerp(const Color(0xFF0C0F16), accent, 0.06)!,
                ]
              : [
                  Color.lerp(_white, accent, 0.12)!,
                  Color.lerp(_white, accent, 0.26)!,
                ],
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: songArt(np) ?? CustomPaint(painter: _WavePainter(accent)),
      ),
    );
  }
}

/// The sound wave shown when a song has no cover.
class _WavePainter extends CustomPainter {
  _WavePainter(this.color);

  final Color color;

  static const _bars = [0.16, 0.3, 0.46, 0.3, 0.6, 0.3, 0.46, 0.3, 0.16];

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width * 0.094;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.034
      ..color = color;
    final glow = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.05
      ..color = color.withValues(alpha: 0.5)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (final p in [glow, paint]) {
      for (var i = 0; i < _bars.length; i++) {
        final x = size.width / 2 + (i - _bars.length ~/ 2) * step;
        final h = _bars[i] * size.height / 2;
        canvas.drawLine(
          Offset(x, size.height / 2 - h),
          Offset(x, size.height / 2 + h),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.np, required this.size, this.solid = false});

  /// Filled with the accent colour.
  final bool solid;

  final NowPlaying np;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = _Look.of(context).accent;
    return Material(
      color: solid ? accent : accent.withValues(alpha: 0.12),
      shape: CircleBorder(
        side: BorderSide(color: accent, width: size / 26),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
        child: SizedBox.square(
          dimension: size,
          child: Icon(
            np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: size * 0.6,
            color: !solid
                ? null
                : ThemeData.estimateBrightnessForColor(accent) ==
                      Brightness.light
                ? Colors.black
                : _white,
          ),
        ),
      ),
    );
  }
}

Widget _skip(BuildContext context, bool next) => IconButton(
  iconSize: 30,
  color: _Look.of(context).ink,
  tooltip: next ? 'Next' : 'Previous',
  icon: Icon(next ? Icons.skip_next_rounded : Icons.skip_previous_rounded),
  onPressed: () => NativeBridge.mediaCommand(next ? 'next' : 'previous'),
);

/// Cockpit's music card.
class _MusicPanel extends StatelessWidget {
  const _MusicPanel();

  @override
  Widget build(BuildContext context) => StreamBuilder<NowPlaying>(
    stream: NativeBridge.nowPlaying,
    builder: (context, snap) {
      final np = snap.data ?? const NowPlaying(access: true);
      final (title, sub, tap) = _song(context, np);
      return _Panel(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 15, 14, 12),
          child: LayoutBuilder(
            builder: (context, box) {
              // Cockpit's card has no room for the wave below the song.
              final tall = box.maxHeight > 150;
              final lines = [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(15, FontWeight.w500),
                ),
                const SizedBox(height: 4),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(12.5, FontWeight.w400, _Look.of(context).soft),
                ),
              ];
              final progress = np.active
                  ? Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: MediaProgress(
                        touch: 26,
                        np: np,
                        color: _Look.of(context).accent,
                      ),
                    )
                  : null;
              return Column(
                children: [
                  Row(
                    children: [
                      _Cover(np: np, size: 67),
                      const SizedBox(width: 18),
                      Expanded(
                        child: tall
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [...lines, ?progress],
                              )
                            : _WaveBeside(
                                np: np,
                                lines: lines,
                                below: progress,
                              ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: tall ? SoundWave(part: np.playing ? 1 : 0) : null,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _skip(context, false),
                      _PlayButton(np: np, size: 40),
                      _skip(context, true),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

/// Neon's big player.
class _PlayerCard extends StatelessWidget {
  const _PlayerCard();

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    void music() => DockButton.open(context, slotById('music'));
    return StreamBuilder<NowPlaying>(
      stream: NativeBridge.nowPlaying,
      builder: (context, snap) {
        final np = snap.data ?? const NowPlaying(access: true);
        final (title, sub, tap) = _song(context, np);
        // Android gives launchers no way to change these; the player has them.
        Widget inPlayer(IconData icon, String name) => IconButton(
          iconSize: 20,
          color: look.ink.withValues(alpha: 0.38),
          tooltip: '$name (opens the player)',
          icon: Icon(icon),
          onPressed: np.active ? NativeBridge.openMediaApp : music,
        );
        return CustomPaint(
          foregroundPainter: _EdgeGlow(
            color: look.accent,
            radius: 16,
            top: true,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: look.night
                    ? const [
                        Color(0xFF2A3140),
                        Color(0xFF171D28),
                        Color(0xFF10141D),
                      ]
                    : look.card,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 14, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _GlyphIcon(
                            _Glyph.notes,
                            size: 20,
                            color: look.accent,
                          ),
                          const SizedBox(width: 14),
                          Text(
                            'NOW PLAYING',
                            style: _text(
                              12.5,
                              FontWeight.w500,
                              look.accent,
                            ).copyWith(letterSpacing: 1),
                          ),
                          const Spacer(),
                          PopupMenuButton<VoidCallback>(
                            iconSize: 20,
                            iconColor: look.ink,
                            tooltip: 'More',
                            onSelected: (run) => run(),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: music,
                                child: const Text('Open music'),
                              ),
                              PopupMenuItem(
                                value: () => _open(
                                  context,
                                  const SettingsScreen(
                                    section: SettingsSection.sound,
                                  ),
                                ),
                                child: const Text('Sound'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _Cover(np: np, size: 104),
                          const SizedBox(width: 22),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _text(20, FontWeight.w600),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _text(14),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 10, 6, 0),
                          child: np.active
                              ? MediaProgress(
                                  touch: 30,
                                  color: look.accent,
                                  np: np,
                                  bar: (part) => SoundWave(part: part),
                                )
                              : const SoundWave(part: 0),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          inPlayer(Icons.shuffle_rounded, 'Shuffle'),
                          _skip(context, false),
                          _PlayButton(np: np, size: 57, solid: true),
                          _skip(context, true),
                          inPlayer(Icons.repeat_rounded, 'Repeat'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bars that fill with colour as the song plays, and rise with the
/// music. Android needs the microphone permission for the rising: until it is
/// given they stand still, and a tap asks for it. Once answered, taps go
/// to the card below.
class SoundWave extends StatefulWidget {
  const SoundWave({super.key, required this.part, this.bars = 24});

  /// How much is in colour, 0–1: the part of the song that has played, or all
  /// of it while music plays where the progress has its own line.
  final double part;

  final int bars;

  @override
  State<SoundWave> createState() => _SoundWaveState();
}

class _SoundWaveState extends State<SoundWave> {
  final _levels = ValueNotifier<List<double>>(const []);
  StreamSubscription<List<double>>? _sub;
  Timer? _quiet;

  /// A tap asks for the permission.
  bool _ask = false;

  @override
  void initState() {
    super.initState();
    Extra.hasSoundPermission().then((ok) {
      if (mounted && !ok) setState(() => _ask = true);
      _start(ok);
    });
  }

  void _start(bool ok) {
    if (!mounted || !ok) return;
    _sub ??= Extra.soundBars.listen((now) {
      _show(now);
      _quiet?.cancel();
      _quiet = Timer.periodic(const Duration(milliseconds: 60), (t) {
        _show(List.filled(now.length, 0));
        if (_levels.value.every((v) => v == 0)) t.cancel();
      });
    });
  }

  /// Up at once, down slowly.
  void _show(List<double> now) {
    final old = _levels.value;
    _levels.value = [
      for (var i = 0; i < now.length; i++)
        math.max(now[i], i < old.length ? old[i] - 0.06 : 0),
    ];
  }

  @override
  void dispose() {
    _sub?.cancel();
    _quiet?.cancel();
    _levels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: !_ask
        ? null
        : () async {
            setState(() => _ask = false);
            _start(await Extra.soundPermission());
          },
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: SoundPainter(
          _levels,
          part: widget.part,
          bars: widget.bars,
          color: _Look.of(context).accent,
          rest: _Look.of(context).ink.withValues(alpha: 0.2),
        ),
      ),
    ),
  );
}

/// The song's lines with a small wave to their right and the progress below.
/// Where it is narrow the lines keep the room.
class _WaveBeside extends StatelessWidget {
  const _WaveBeside({required this.np, required this.lines, this.below});

  final NowPlaying np;
  final List<Widget> lines;
  final Widget? below;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wave = math.min(box.maxWidth - 88, 64.0);
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: lines,
                ),
              ),
              if (wave >= 26) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: wave,
                  height: 28,
                  child: SoundWave(
                    part: np.playing ? 1 : 0,
                    bars: wave > 44 ? 10 : 6,
                  ),
                ),
              ],
            ],
          ),
          ?below,
        ],
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Neon: car card, speed and trip
// ---------------------------------------------------------------------------

class _CarCard extends StatelessWidget {
  const _CarCard();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final look = _Look.of(context);
    final paint = s.carImagePath == null ? s.carPaint?.label : null;
    final second = paint ?? s.carPlate;
    String saved(String address) => address.isEmpty ? 'Tap to set' : address;
    return DecoratedBox(
      decoration: look.panel(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showCarSheet(context),
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: s.carName.isEmpty
                                ? 'My car'
                                : '${s.carBrand} ',
                          ),
                          TextSpan(
                            text: s.carModelName.toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(17),
                    ),
                    Text(
                      second.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(11, FontWeight.w400, look.soft),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned(
                    left: 10,
                    right: 12,
                    bottom: 2,
                    height: 15,
                    child: CustomPaint(painter: _RingPainter(look.accent)),
                  ),
                  const Positioned(
                    left: 18,
                    right: 20,
                    top: 7,
                    bottom: -7,
                    child: _Car(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            _pair(
              _PlaceTile(
                icon: Icons.home_rounded,
                title: 'Home',
                sub: saved(s.homeAddress),
                onTap: () => WhereToCard.goSaved(context, s.homeAddress),
              ),
              _PlaceTile(
                icon: Icons.work_outline_rounded,
                title: 'Work',
                sub: saved(s.workAddress),
                onTap: () => WhereToCard.goSaved(context, s.workAddress),
              ),
            ),
            const SizedBox(height: 7),
            _pair(
              _PlaceTile(
                icon: Icons.local_gas_station_outlined,
                title: 'Fuel',
                sub: 'Nearby stations',
                onTap: () => _open(context, const NearbyScreen()),
              ),
              _PlaceTile(
                icon: Icons.local_parking_rounded,
                boxed: true,
                title: 'Parking',
                sub: 'Nearby',
                onTap: () =>
                    _open(context, const NearbyScreen(kind: PlaceKind.parking)),
              ),
            ),
            const SizedBox(height: 11),
            SizedBox(
              height: 33,
              child: _Panel(
                radius: 16.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16.5),
                  color: look.accent.withValues(alpha: 0.12),
                  border: Border.all(color: look.accentDark, width: 1.2),
                ),
                onTap: LiveMap.openNav,
                child: Row(
                  children: [
                    const SizedBox(width: 24),
                    const Icon(Icons.navigation_outlined, size: 18),
                    const SizedBox(width: 14),
                    Expanded(child: Text('Open Maps', style: _text(13.5))),
                    const Icon(Icons.chevron_right_rounded, size: 18),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _pair(Widget a, Widget b) => SizedBox(
    height: 47,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    ),
  );
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.boxed = false,
  });

  /// Puts a frame round the icon.
  final bool boxed;

  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Panel(
    radius: 10,
    onTap: onTap,
    child: Row(
      children: [
        const SizedBox(width: 11),
        if (boxed)
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(left: 1, right: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: _Look.of(context).accent, width: 2),
            ),
            child: Icon(icon, size: 14, color: _Look.of(context).accent),
          )
        else
          Icon(icon, size: 25, color: _Look.of(context).accent),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _text(12.5, FontWeight.w500)),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(9.5, FontWeight.w400, _Look.of(context).soft),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
      ],
    ),
  );
}

/// The glowing ring the car stands on.
class _RingPainter extends CustomPainter {
  _RingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas
      ..drawOval(r, Paint()..color = color.withValues(alpha: 0.16))
      ..drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = color.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = Color.lerp(color, _white, 0.2)!,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color;
}

class _SpeedTripCard extends StatelessWidget {
  const _SpeedTripCard();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final look = _Look.of(context);
    return _Panel(
      onTap: () => _open(context, const TripComputerScreen()),
      child: ListenableBuilder(
        listenable: drive,
        builder: (context, _) {
          final color = drive.overLimit ? alertRed : null;
          Widget figure(String name, String value) => Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: _text(11.5, FontWeight.w400, look.soft)),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: _text(19, FontWeight.w600)),
                ),
              ],
            ),
          );
          return Row(
            children: [
              SizedBox(
                width: 142,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: drive.shownKmh),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, speed, _) => CustomPaint(
                    painter: _ArcPainter(
                      part: Units.show(speed) / Units.dialMax(240),
                      color: color ?? look.accent,
                      ink: look.ink,
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 14,
                          width: 120,
                          top: 33,
                          child: Column(
                            children: [
                              Text(
                                Units.speedNumber(speed),
                                style: _text(
                                  36,
                                  FontWeight.w700,
                                  color,
                                ).copyWith(height: 1),
                              ),
                              const _SpeedUnit(size: 12),
                            ],
                          ),
                        ),
                        if (drive.activeLimit > 0)
                          Positioned(
                            left: 102,
                            top: 60,
                            child: Transform.scale(
                              scale: 0.75,
                              child: LimitSign(
                                limit: drive.activeLimit,
                                active: drive.overLimit,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              figure('Trip', Units.distance(drive.tripKm)),
              const SizedBox(width: 10),
              figure('Time', _driveTime()),
              const SizedBox(width: 12),
            ],
          );
        },
      ),
    );
  }
}

/// The arc round Neon's speed.
class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.part, required this.color, required this.ink});

  final Color ink;

  final double part;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: const Offset(74, 59), radius: 46);
    Paint line(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6.5
      ..color = c;
    const start = math.pi * 160 / 180, sweep = math.pi * 220 / 180;
    canvas.drawArc(r, start, sweep, false, line(ink.withValues(alpha: 0.13)));
    if (part > 0) {
      canvas.drawArc(
        r,
        start,
        sweep * part.clamp(0.0, 1.0),
        false,
        line(color),
      );
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.part != part || old.color != color || old.ink != ink;
}
