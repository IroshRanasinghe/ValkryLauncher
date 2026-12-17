// Classic, Halo, Dashboard and Minimal: their own arrangements, built from the
// same top bar, dock, panels and colours as Cockpit and Neon.
part of 'cockpit_layouts.dart';

/// The frame they share: top bar above, dock below, [child] between them.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.layout,
    required this.night,
    required this.child,
    this.pill,
    this.pillAt = Alignment.bottomCenter,
    this.clock = true,
    this.dock = const _Dock(),
  });

  final Widget dock;
  final HomeLayout layout;
  final bool night;
  final Widget child;

  /// The "Finish setup" reminder, and where it fits.
  final Widget? pill;
  final Alignment pillAt;
  final bool clock;

  @override
  Widget build(BuildContext context) => _Canvas(
    look: CockpitLook.of(layout, night: night),
    builder: (context, w, _) => Column(
      children: [
        _TopBar(clock: clock),
        const SizedBox(height: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 25),
            child: Stack(
              children: [
                Positioned.fill(child: child),
                if (pill != null)
                  Align(
                    alignment: pillAt,
                    child: SizedBox(height: 30, child: FittedBox(child: pill)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(width: w * 0.898, height: 74, child: dock),
        const SizedBox(height: 21),
      ],
    ),
  );
}

const _gap = SizedBox(width: 13, height: 13);

// ---------------------------------------------------------------------------
// Classic: speed, a big car, then music and weather
// ---------------------------------------------------------------------------

class ClassicBody extends StatelessWidget {
  const ClassicBody({super.key, required this.night, this.pill});

  final bool night;

  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Frame(
    layout: HomeLayout.classic,
    night: night,
    pill: pill,
    pillAt: Alignment.topCenter,
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 265, child: _SpeedPanel()),
        _gap,
        Expanded(child: _BigCar()),
        _gap,
        SizedBox(
          width: 265,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _MusicPanel()),
              _gap,
              SizedBox(height: 84, child: _WeatherPanel()),
            ],
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Halo: a big dial in the middle over a horizon of light, with the weather and
// the drive beside it and the music in the dock
// ---------------------------------------------------------------------------

class HaloBody extends StatelessWidget {
  const HaloBody({super.key, required this.night, this.pill});

  final bool night;

  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Frame(
    layout: HomeLayout.halo,
    night: night,
    pill: pill,
    pillAt: Alignment.bottomLeft,
    dock: const _Dock(player: true),
    child: Builder(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _HorizonPainter(_Look.of(context).accent),
            ),
          ),
          const Row(
            children: [
              SizedBox(
                width: 230,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [CarStatusStrip(), _gap, _HaloWeather()],
                  ),
                ),
              ),
              // Down on the horizon, also on taller screens.
              Expanded(
                child: SizedBox(
                  height: double.infinity,
                  child: FittedBox(
                    alignment: Alignment.bottomCenter,
                    child: _HaloDial(),
                  ),
                ),
              ),
              SizedBox(width: 230, child: _HaloStats()),
            ],
          ),
        ],
      ),
    ),
  );
}

class _HaloDial extends StatelessWidget {
  const _HaloDial();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final look = _Look.of(context);
    return SizedBox(
      width: 370,
      height: 308,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(context, const TripComputerScreen()),
              child: ListenableBuilder(
                listenable: drive,
                builder: (context, _) {
                  final over = drive.overLimit;
                  final arc = speedArcColor(drive);
                  return TweenAnimationBuilder<double>(
                    tween: Tween(end: drive.shownKmh),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, speed, _) => CustomPaint(
                      painter: GaugePainter(
                        speed: Units.show(speed),
                        limit: Units.show(drive.activeLimit),
                        over: over,
                        dark: look.night,
                        strokeFactor: 0.055,
                        arcColor: arc == AppSettings.instance.accentColor
                            ? look.accent
                            : arc,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 88),
                        child: Column(
                          children: [
                            Text(
                              Units.speedNumber(speed),
                              style: _text(
                                92,
                                FontWeight.w800,
                                over ? alertRed : null,
                              ).copyWith(height: 1),
                            ),
                            const SizedBox(height: 4),
                            const _SpeedUnit(size: 16, wide: true),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          ListenableBuilder(
            listenable: drive,
            builder: (context, _) => drive.activeLimit > 0
                ? Align(
                    alignment: Alignment.topRight,
                    child: LimitSign(
                      limit: drive.activeLimit,
                      active: drive.overLimit,
                    ),
                  )
                : const SizedBox(),
          ),
          // The car sits in the open bottom of the dial, on the horizon.
          const Positioned(
            left: 70,
            right: 70,
            bottom: 0,
            height: 92,
            child: _Car(),
          ),
        ],
      ),
    );
  }
}

/// The weather without a panel round it, or the next turn while navigating.
class _HaloWeather extends StatelessWidget {
  const _HaloWeather();

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) => snap.data?.active == true
        ? const SizedBox(width: 230, height: 84, child: _WeatherPanel())
        : _weather(context),
  );

  Widget _weather(BuildContext context) {
    final w = WeatherService.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _WeatherPanel._details(context),
      child: ListenableBuilder(
        listenable: w,
        builder: (context, _) {
          final (icon, label) = w.condition;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 44, color: _Look.of(context).accent),
                  const SizedBox(width: 10),
                  Icon(
                    Icons.near_me_rounded,
                    size: 14,
                    color: _Look.of(context).soft,
                  ),
                  const SizedBox(width: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      w.place ?? 'Here',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(14, FontWeight.w500, _Look.of(context).soft),
                    ),
                  ),
                ],
              ),
              Text(
                w.temp == null ? '--°' : '${w.temp!.round()}°',
                style: _text(57, FontWeight.w700),
              ),
              if (w.high != null && w.low != null)
                Text(
                  '${w.high!.round()}° / ${w.low!.round()}°',
                  style: _text(16, FontWeight.w500, _Look.of(context).soft),
                ),
              const SizedBox(height: 5),
              Text(label, style: _text(16, FontWeight.w600)),
            ],
          );
        },
      ),
    );
  }
}

class _HaloStats extends StatelessWidget {
  const _HaloStats();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context, const TripComputerScreen()),
      child: ListenableBuilder(
        listenable: drive,
        builder: (context, _) {
          final mins = drive.driveTime.inMinutes;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _stat(
                context,
                'TRIP',
                Units.show(drive.tripKm).toStringAsFixed(1),
                Units.distanceUnit,
              ),
              const SizedBox(height: 16),
              mins >= 60
                  ? _stat(
                      context,
                      'DRIVE',
                      '${mins ~/ 60}:${(mins % 60).toString().padLeft(2, '0')}',
                      'h',
                    )
                  : _stat(context, 'DRIVE', '$mins', 'min'),
              const SizedBox(height: 16),
              _stat(
                context,
                'HEADING',
                drive.headingDeg == null ? '--' : drive.headingLabel,
                '',
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(BuildContext context, String name, String value, String unit) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            name,
            style: _text(
              12,
              FontWeight.w500,
              _Look.of(context).soft,
            ).copyWith(letterSpacing: 1.6),
          ),
          Text.rich(
            TextSpan(
              text: value,
              children: [
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: _text(14, FontWeight.w500, _Look.of(context).soft),
                  ),
              ],
            ),
            style: _text(32, FontWeight.w700),
          ),
        ],
      );
}

/// A wide, shallow arc of light with a soft glow on the road below it.
class _HorizonPainter extends CustomPainter {
  _HorizonPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final line = Path()
      ..moveTo(0, h - 25)
      ..quadraticBezierTo(w / 2, h - 73, w, h - 25);
    final clear = color.withValues(alpha: 0);
    final fade = LinearGradient(
      colors: [clear, color, color, clear],
      stops: const [0.02, 0.35, 0.65, 0.98],
    ).createShader(Offset.zero & size);
    canvas
      ..drawPath(
        Path.from(line)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()
          ..shader = RadialGradient(
            center: Alignment.bottomCenter,
            radius: 1.2,
            colors: [color.withValues(alpha: 0.3), clear],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..shader = fade
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..shader = fade,
      );
  }

  @override
  bool shouldRepaint(_HorizonPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Dashboard: places and weather, music over the car, speed
// ---------------------------------------------------------------------------

class DashboardBody extends StatelessWidget {
  const DashboardBody({super.key, required this.night, this.pill});

  final bool night;

  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Frame(
    layout: HomeLayout.dashboard,
    night: night,
    pill: pill,
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 30,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _PlacesPanel()),
              _gap,
              SizedBox(height: 84, child: _WeatherPanel()),
            ],
          ),
        ),
        _gap,
        Expanded(
          flex: 42,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 90, child: _PlayerBar()),
              _gap,
              Expanded(child: _BigCar()),
            ],
          ),
        ),
        _gap,
        Expanded(flex: 26, child: _SpeedPanel()),
      ],
    ),
  );
}

/// A search box over the saved places and the ones nearby.
class _PlacesPanel extends StatelessWidget {
  const _PlacesPanel();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final look = _Look.of(context);
    void nearby(PlaceKind kind) => _open(context, NearbyScreen(kind: kind));
    Widget place(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 26, color: look.accent),
            const SizedBox(height: 6),
            FittedBox(child: Text(label, style: _text(12))),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: look.panel(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            SizedBox(
              height: 50,
              child: _Panel(
                radius: 12,
                onTap: () => searchPlace(context),
                child: Row(
                  children: [
                    const SizedBox(width: 13),
                    const Icon(Icons.search_rounded, size: 25),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'Where to?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _text(16, FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                    Icons.local_gas_station_outlined,
                    'Fuel',
                    () => nearby(PlaceKind.fuel),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  place(
                    Icons.local_parking_rounded,
                    'Parking',
                    () => nearby(PlaceKind.parking),
                  ),
                  place(
                    Icons.signpost_outlined,
                    'Highway',
                    () => _open(context, const ExpresswaysScreen()),
                  ),
                  place(Icons.navigation_outlined, 'Maps', LiveMap.openNav),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Minimal: a huge clock and the car
// ---------------------------------------------------------------------------

class MinimalBody extends StatelessWidget {
  const MinimalBody({super.key, required this.night, this.pill});

  final bool night;

  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Frame(
    layout: HomeLayout.minimal,
    night: night,
    pill: pill,
    pillAt: Alignment.bottomRight,
    clock: false, // it has its own, much bigger
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _BigClock()),
              _WeatherAndSpeed(),
              SizedBox(height: 16),
              SizedBox(width: 400, height: 64, child: _PlainPlayer()),
            ],
          ),
        ),
        _gap,
        Expanded(flex: 5, child: _BigCar()),
      ],
    ),
  );
}

class _BigClock extends StatefulWidget {
  const _BigClock();

  @override
  State<_BigClock> createState() => _BigClockState();
}

class _BigClockState extends State<_BigClock> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                DateFormat('h:mm').format(now),
                style: _text(
                  130,
                  FontWeight.w300,
                ).copyWith(height: 1, letterSpacing: -3),
              ),
              const SizedBox(width: 12),
              Text(
                DateFormat('a').format(now),
                style: _text(24, FontWeight.w400, _Look.of(context).soft),
              ),
            ],
          ),
          Text(
            DateFormat('EEEE, d MMMM').format(now),
            style: _text(22, FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// Minimal's music, straight on the background like the clock above it: the
/// song and its buttons, or just a way to start some when nothing is on.
class _PlainPlayer extends StatelessWidget {
  const _PlainPlayer();

  @override
  Widget build(BuildContext context) => StreamBuilder<NowPlaying>(
    stream: NativeBridge.nowPlaying,
    builder: (context, snap) {
      final look = _Look.of(context);
      final np = snap.data ?? const NowPlaying(access: true);
      final (title, sub, tap) = _song(context, np);
      if (!np.active) {
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: look.ink,
              iconColor: look.accent,
              iconSize: 26,
              minimumSize: const Size(0, 52),
              // The icon lines up with the speed and weather above.
              padding: const EdgeInsets.only(right: 16),
            ),
            onPressed: !np.access
                ? tap
                : () async {
                    if (!await CarStart.resumeMusic()) tap();
                  },
            icon: Icon(
              np.access ? Icons.play_arrow_rounded : Icons.music_note_rounded,
            ),
            label: Text(
              np.access ? 'Play music' : title,
              style: _text(16, FontWeight.w500),
            ),
          ),
        );
      }
      return Row(
        children: [
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: tap,
                child: Row(
                  children: [
                    _Cover(np: np, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _WaveBeside(
                        np: np,
                        lines: [
                          for (final (line, style) in [
                            (title, _text(16, FontWeight.w500)),
                            (sub, _text(13, FontWeight.w400, look.soft)),
                          ])
                            if (line.isNotEmpty)
                              Text(
                                line,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: style,
                              ),
                        ],
                        below: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: MediaProgress(
                            np: np,
                            color: look.accent,
                            touch: 22,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _skip(context, false),
          _PlayButton(np: np, size: 42),
          _skip(context, true),
        ],
      );
    },
  );
}

class _WeatherAndSpeed extends StatelessWidget {
  const _WeatherAndSpeed();

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance, drive = DriveTracker.instance;
    final accent = _Look.of(context).accent;
    return StreamBuilder<NavInfo>(
      stream: NativeBridge.nav,
      builder: (context, snap) => ListenableBuilder(
        listenable: Listenable.merge([w, drive]),
        builder: (context, _) {
          final nav = snap.data;
          final turning = nav?.active == true;
          final icon = w.condition.$1;
          return Row(
            children: [
              Icon(Icons.speed_rounded, size: 22, color: accent),
              const SizedBox(width: 8),
              Text(
                Units.speed(drive.shownKmh),
                style: _text(
                  16,
                  FontWeight.w700,
                  drive.overLimit ? alertRed : null,
                ),
              ),
              const SizedBox(width: 22),
              Icon(
                turning ? Icons.turn_right_rounded : icon,
                size: 22,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  turning
                      ? '${nav!.title}  ${nav.text}'
                      : '${w.temp == null ? '--' : w.temp!.round()}°C  '
                            '${w.conditionAndPlace}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(16, FontWeight.w400, _Look.of(context).soft),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared pieces
// ---------------------------------------------------------------------------

/// The speed unit, or a way to allow the location the speed comes from.
class _SpeedUnit extends StatelessWidget {
  const _SpeedUnit({required this.size, this.wide = false});

  /// In spaced capitals.
  final bool wide;

  final double size;

  @override
  Widget build(BuildContext context) => DriveTracker.instance.permissionDenied
      ? InkWell(
          onTap: Geolocator.openAppSettings,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              'Allow location',
              style: _text(13, FontWeight.w500, _Look.of(context).accent),
            ),
          ),
        )
      : Text(
          wide ? Units.speedUnit.toUpperCase() : Units.speedUnit,
          style: _text(
            size,
            FontWeight.w400,
            wide ? _Look.of(context).soft : null,
          ).copyWith(letterSpacing: wide ? 3 : null),
        );
}

/// Cockpit's dial and drive figures on a panel.
class _SpeedPanel extends StatelessWidget {
  const _SpeedPanel();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: _Look.of(context).panel(16),
    child: const Padding(
      padding: EdgeInsets.fromLTRB(8, 12, 8, 14),
      child: Column(
        children: [
          Expanded(
            child: Center(child: FittedBox(child: _Dial())),
          ),
          SizedBox(height: 8),
          _DriveStats(),
        ],
      ),
    ),
  );
}

/// The car as big as fits, on a line of light, with its warnings.
class _BigCar extends StatelessWidget {
  const _BigCar();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: const _Car(floor: true)),
      const Positioned(left: 0, top: 0, child: CarStatusStrip()),
    ],
  );
}

/// The light under the car, where its wheels touch the ground.
class _FloorPainter extends CustomPainter {
  _FloorPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * 0.835;
    final pool = Rect.fromLTRB(
      -size.width * 0.08,
      y - size.height * 0.3,
      size.width * 1.08,
      y,
    );
    final clear = color.withValues(alpha: 0);
    canvas.drawRect(
      pool,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.bottomCenter,
          radius: 3,
          colors: [color.withValues(alpha: 0.3), clear],
        ).createShader(pool),
    );
    canvas.drawRect(
      Rect.fromLTWH(pool.left, y, pool.width, 3.5),
      Paint()
        ..shader = LinearGradient(
          colors: [clear, color, clear],
        ).createShader(pool),
    );
  }

  @override
  bool shouldRepaint(_FloorPainter old) => old.color != color;
}

/// The music player in one row.
class _PlayerBar extends StatelessWidget {
  const _PlayerBar({this.docked = false});

  /// Smaller and with a plain background, to sit in the dock.
  final bool docked;

  @override
  Widget build(BuildContext context) => StreamBuilder<NowPlaying>(
    stream: NativeBridge.nowPlaying,
    builder: (context, snap) {
      final np = snap.data ?? const NowPlaying(access: true);
      final (title, sub, tap) = _song(context, np);
      return _Panel(
        decoration: docked
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: _Look.of(context).ink.withValues(alpha: 0.06),
              )
            : null,
        onTap: tap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(docked ? 7 : 12, 0, docked ? 0 : 6, 0),
          child: Row(
            children: [
              _Cover(np: np, size: docked ? 43 : 62),
              SizedBox(width: docked ? 10 : 13),
              Expanded(
                child: _WaveBeside(
                  np: np,
                  lines: [
                    for (final (line, style) in [
                      (title, _text(docked ? 13 : 15, FontWeight.w500)),
                      (
                        sub,
                        _text(
                          docked ? 11 : 12.5,
                          FontWeight.w400,
                          _Look.of(context).soft,
                        ),
                      ),
                    ])
                      Padding(
                        padding: EdgeInsets.only(bottom: docked ? 1 : 3),
                        child: Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                  ],
                  below: np.active
                      ? MediaProgress(
                          np: np,
                          color: _Look.of(context).accent,
                          touch: docked ? 18 : 28,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 4),
              _skip(context, false),
              _PlayButton(np: np, size: docked ? 38 : 42),
              _skip(context, true),
            ],
          ),
        ),
      );
    },
  );
}
