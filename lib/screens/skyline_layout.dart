// Skyline: the car in the open, with speed on the left, music and weather
// above and a dock that marks what was opened.
part of 'cockpit_layouts.dart';

class SkylineBody extends StatelessWidget {
  const SkylineBody({super.key, required this.night, this.pill});

  final bool night;

  /// The "Finish setup" reminder.
  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Canvas(
    look: CockpitLook.of(HomeLayout.skyline, night: night),
    builder: (context, w, h) => Stack(
      children: [
        // The reflection runs under the dock.
        Positioned(
          left: 244 + (w - 244) * 0.04,
          right: (w - 244) * 0.12,
          top: 172,
          bottom: 70,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: math.min(w * 0.475, 480),
              child: const _Car(),
            ),
          ),
        ),
        const Positioned(left: 0, right: 0, top: 0, child: _TopBar()),
        Positioned(
          left: 16,
          width: 228,
          top: 61,
          height: h - 193,
          child: const _SegmentSpeed(),
        ),
        const Positioned(
          left: 252,
          right: 227,
          top: 61,
          height: 102,
          child: _SkylineMusic(),
        ),
        const Positioned(
          right: 16,
          width: 201,
          top: 61,
          height: 102,
          child: _SkylineWeather(),
        ),
        const Positioned(left: 254, top: 172, child: CarStatusStrip()),
        if (pill != null)
          Positioned(
            right: 16,
            top: 172,
            height: 30,
            child: FittedBox(child: pill),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: h - 76,
          height: 61,
          child: const _SkylineDock(),
        ),
      ],
    ),
  );
}

/// A see-through panel with accent light along its bottom edge, fading up the
/// sides until [reach] of its height.
class _GlowPanel extends StatelessWidget {
  const _GlowPanel({required this.child, this.reach = 0.6, this.onTap});

  final Widget child;
  final double reach;
  final VoidCallback? onTap;

  static const radius = 12.0;

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    return CustomPaint(
      foregroundPainter: _PanelGlow(look.accent, look.edge, reach, radius),
      child: _Panel(
        radius: radius,
        onTap: onTap,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: look.night
                ? const [Color(0xEB151922), Color(0xE0070A11)]
                : const [Color(0xF2FFFFFF), Color(0xE6F4F6F9)],
          ),
        ),
        child: child,
      ),
    );
  }
}

class _PanelGlow extends CustomPainter {
  _PanelGlow(this.color, this.edge, this.reach, this.radius);

  final Color color, edge;
  final double reach, radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      r.deflate(0.5),
      Radius.circular(radius),
    );
    Paint light(double width, double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        stops: [0, reach * 0.3, reach],
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.5),
          color.withValues(alpha: 0),
        ],
      ).createShader(r);
    canvas
      ..drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge,
      )
      ..drawRRect(
        shape,
        light(4, 0.55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..drawRRect(shape, light(1.4, 1));
  }

  @override
  bool shouldRepaint(_PanelGlow old) =>
      old.color != color ||
      old.edge != edge ||
      old.reach != reach ||
      old.radius != radius;
}

// ---------------------------------------------------------------------------
// Speed
// ---------------------------------------------------------------------------

class _SegmentSpeed extends StatelessWidget {
  const _SegmentSpeed();

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    final drive = DriveTracker.instance;
    return _GlowPanel(
      reach: 0.75,
      onTap: () => _open(context, const TripComputerScreen()),
      child: Stack(
        children: [
          Positioned(
            left: 14,
            top: 9,
            child: Row(
              children: [
                _GlyphIcon(_Glyph.gauge, size: 15, color: look.ink),
                const SizedBox(width: 7),
                Text(
                  'SPEED',
                  style: _text(10, FontWeight.w600).copyWith(letterSpacing: 1),
                ),
              ],
            ),
          ),
          Positioned(left: 12, top: 31, child: _underline(look.accent)),
          Positioned(
            left: 6,
            right: 6,
            top: 38,
            bottom: 68,
            child: FittedBox(
              child: ListenableBuilder(
                listenable: drive,
                builder: (context, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: drive.shownKmh),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, speed, _) => _dial(context, speed),
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: drive,
            builder: (context, _) => drive.activeLimit > 0
                ? Positioned(
                    right: 8,
                    top: 8,
                    child: SizedBox.square(
                      dimension: 30,
                      child: FittedBox(
                        child: LimitSign(
                          limit: drive.activeLimit,
                          active: drive.overLimit,
                        ),
                      ),
                    ),
                  )
                : const SizedBox(),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 66,
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    look.ink.withValues(alpha: 0),
                    look.ink.withValues(alpha: 0.14),
                    look.ink.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 17,
            right: 8,
            bottom: 11,
            height: 48,
            child: ListenableBuilder(
              listenable: drive,
              builder: (context, _) => Row(
                children: [
                  _stat(
                    context,
                    'TRIP',
                    Units.distance(drive.tripKm),
                    const _RoadIcon(size: 12),
                  ),
                  _line(look),
                  _stat(
                    context,
                    'DRIVE',
                    _driveTime(),
                    Icon(
                      Icons.access_time_rounded,
                      size: 13,
                      color: look.accent,
                    ),
                  ),
                  _line(look),
                  _stat(
                    context,
                    'HEADING',
                    drive.headingDeg == null ? '--' : drive.headingLabel,
                    Icon(Icons.explore_outlined, size: 13, color: look.accent),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _underline(Color accent) => Row(
    children: [
      Container(width: 17, height: 2.4, color: accent),
      Container(
        width: 54,
        height: 1.2,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, accent.withValues(alpha: 0)],
          ),
        ),
      ),
    ],
  );

  Widget _line(CockpitLook look) => Container(
    width: 1,
    height: 34,
    margin: const EdgeInsets.only(right: 15),
    color: look.ink.withValues(alpha: 0.1),
  );

  Widget _stat(BuildContext context, String name, String value, Widget icon) =>
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 14, child: Center(child: icon)),
              const SizedBox(height: 4),
              Text(
                name,
                style: _text(
                  8.5,
                  FontWeight.w500,
                  _Look.of(context).soft,
                ).copyWith(letterSpacing: 0.9),
              ),
              const SizedBox(height: 4),
              Text(value, style: _text(13.5, FontWeight.w600)),
            ],
          ),
        ),
      );

  Widget _dial(BuildContext context, double speed) {
    final look = _Look.of(context);
    final drive = DriveTracker.instance;
    final max = Units.dialMax(180);
    final over = drive.overLimit;
    Widget mark(double x, double y, double value) => Positioned(
      left: _SegmentPainter.centre.dx + x - 20,
      top: _SegmentPainter.centre.dy + y - 7,
      width: 40,
      child: Text(
        '${value.round()}',
        textAlign: TextAlign.center,
        style: _text(10, FontWeight.w400, look.soft),
      ),
    );
    return SizedBox(
      width: 216,
      height: 164,
      child: CustomPaint(
        painter: _SegmentPainter(
          part: (Units.show(speed) / max).clamp(0, 1),
          color: over ? alertRed : look.accent,
          night: look.night,
        ),
        child: Stack(
          children: [
            mark(-57, 37, 0),
            mark(-43, -49, max / 3),
            mark(43, -49, max * 2 / 3),
            mark(57, 37, max),
            Positioned(
              left: 0,
              right: 0,
              top: _SegmentPainter.centre.dy - 33,
              child: Column(
                children: [
                  Text(
                    Units.speedNumber(speed),
                    style: _text(
                      57,
                      FontWeight.w700,
                      over ? alertRed : null,
                    ).copyWith(height: 1.1),
                  ),
                  drive.permissionDenied
                      ? const _SpeedUnit(size: 11)
                      : Text(
                          Units.speedUnit.toUpperCase(),
                          style: _text(11.5, FontWeight.w400, look.soft),
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A wide band of small blocks that fill up with the speed, inside a thin
/// line of light.
class _SegmentPainter extends CustomPainter {
  _SegmentPainter({
    required this.part,
    required this.color,
    required this.night,
  });

  /// How full the band is, 0–1.
  final double part;
  final Color color;
  final bool night;

  static const centre = Offset(108, 106);
  static const _start = 150 * math.pi / 180, _sweep = 240 * math.pi / 180;
  static const _count = 54;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = night ? _white : Colors.black;
    void arc(double radius, double from, double to, Paint p) => canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      _start + _sweep * from,
      _sweep * (to - from),
      false,
      p..style = PaintingStyle.stroke,
    );
    // The darker middle the number stands on.
    canvas.drawCircle(
      centre,
      47,
      Paint()..color = ink.withValues(alpha: night ? 0.035 : 0.03),
    );
    arc(102, 0, 1, Paint()..color = ink.withValues(alpha: 0.2));
    arc(67, 0, 1, Paint()..color = ink.withValues(alpha: 0.1));
    if (part > 0) {
      arc(
        102,
        0,
        part,
        Paint()
          ..strokeWidth = 3.5
          ..color = color.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      arc(
        102,
        0,
        part,
        Paint()
          ..strokeWidth = 1.6
          ..color = Color.lerp(color, _white, 0.25)!,
      );
    }
    for (var i = 0; i < _count; i++) {
      final lit = part > 0 && (i + 0.5) / _count <= part;
      arc(
        83.5,
        (i + 0.1) / _count,
        (i + 0.9) / _count,
        Paint()
          ..strokeWidth = 25
          ..color = lit ? color : ink.withValues(alpha: night ? 0.17 : 0.14),
      );
    }
  }

  @override
  bool shouldRepaint(_SegmentPainter old) =>
      old.part != part || old.color != color || old.night != night;
}

// ---------------------------------------------------------------------------
// Music
// ---------------------------------------------------------------------------

class _SkylineMusic extends StatelessWidget {
  const _SkylineMusic();

  @override
  Widget build(BuildContext context) => StreamBuilder<NowPlaying>(
    stream: NativeBridge.nowPlaying,
    builder: (context, snap) {
      final look = _Look.of(context);
      final np = snap.data ?? const NowPlaying(access: true);
      final (title, sub, tap) = _song(context, np);
      return _GlowPanel(
        onTap: tap,
        child: Stack(
          children: [
            Positioned(left: 13, top: 12, child: _cover(look, np)),
            Positioned(
              left: 102,
              right: 152,
              top: 11,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (line, style) in [
                    ('MUSIC', _text(9.5, FontWeight.w500, look.accent)),
                    (title, _text(14.5, FontWeight.w500)),
                    (
                      np.access && !np.active
                          ? 'Tap to open your music app'
                          : sub,
                      _text(10.5, FontWeight.w400, look.soft),
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                  if (np.active) MediaProgress(np: np, color: look.accent),
                ],
              ),
            ),
            Positioned(
              right: 12,
              top: 8,
              child: Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: look.ink.withValues(alpha: 0.35),
              ),
            ),
            Positioned(
              right: 9,
              top: 34,
              height: 48,
              child: Row(
                children: [
                  _skip(context, false),
                  _PlayButton(np: np, size: 40),
                  _skip(context, true),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _cover(CockpitLook look, NowPlaying np) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: SizedBox.square(
      dimension: 77,
      child:
          songArt(np) ??
          ColoredBox(
            color: look.accent.withValues(alpha: 0.14),
            child: Center(
              child: _GlyphIcon(_Glyph.notes, size: 23, color: look.ink),
            ),
          ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Weather (the next turn while navigating)
// ---------------------------------------------------------------------------

class _SkylineWeather extends StatelessWidget {
  const _SkylineWeather();

  /// The area, asked for in steps of about 5 km: often enough for a name, and
  /// the free name service isn't asked at every turn.
  static String? _place() {
    final p = DriveTracker.instance.lastPosition;
    double step(double v) => (v * 20).round() / 20;
    return p == null
        ? null
        : PlaceNames.instance.of(step(p.latitude), step(p.longitude));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) => snap.data?.active == true
        ? const _WeatherPanel()
        : ListenableBuilder(
            listenable: Listenable.merge([
              WeatherService.instance,
              PlaceNames.instance,
            ]),
            builder: (context, _) => _card(context),
          ),
  );

  Widget _card(BuildContext context) {
    final w = WeatherService.instance;
    final accent = _Look.of(context).accent;
    String deg(double? v) => v == null ? '--°' : '${v.round()}°';
    return _Panel(
      radius: 12,
      onTap: () => _WeatherPanel._details(context),
      child: Stack(
        children: [
          Positioned(
            left: 13,
            top: 10,
            child: Row(
              children: [
                Container(width: 20, height: 2.6, color: accent),
                const SizedBox(width: 10),
                Text(
                  'WEATHER',
                  style: _text(
                    9.5,
                    FontWeight.w600,
                  ).copyWith(letterSpacing: 0.4),
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            top: 9,
            child: SizedBox.square(
              dimension: 30,
              child: FittedBox(child: _icon(w, _Look.of(context).ink)),
            ),
          ),
          Positioned(
            left: 13,
            right: 48,
            top: 29,
            child: Row(
              children: [
                const Icon(Icons.place_rounded, size: 13),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _place() ?? 'Here',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(11.5, FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 13,
            top: 51,
            child: Text.rich(
              TextSpan(
                text: deg(w.high),
                children: [
                  TextSpan(
                    text: ' / ${deg(w.low)}',
                    style: const TextStyle(fontWeight: FontWeight.w400),
                  ),
                ],
              ),
              style: _text(17, FontWeight.w600),
            ),
          ),
          Positioned(
            left: 13,
            right: 10,
            top: 76,
            height: 12,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  text: 'Now ',
                  children: [
                    TextSpan(
                      text: [
                        deg(w.temp),
                        w.condition.$2,
                        if (w.sunset != null)
                          'Sunset ${DateFormat('HH:mm').format(w.sunset!)}',
                      ].join('  ·  '),
                      style: const TextStyle(fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
                style: _text(9, FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Outlined, like the dock: a cloud with rain falling from it, and so on.
  Widget _icon(WeatherService w, Color ink) {
    final c = w.code;
    if (c == 0) {
      return Icon(
        w.isNight ? Icons.nightlight_outlined : Icons.wb_sunny_outlined,
      );
    }
    if (c == null || c <= 3) {
      return const Icon(Icons.cloud_outlined);
    }
    final rain = c > 48 && (c <= 67 || c >= 80);
    return rain
        ? CustomPaint(size: const Size(24, 24), painter: _RainPainter(ink))
        : Icon(w.condition.$1);
  }
}

/// An outlined cloud over three slanted drops.
class _RainPainter extends CustomPainter {
  _RainPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(6, 15.5)
        ..arcToPoint(const Offset(5.6, 7.6), radius: const Radius.circular(4))
        ..arcToPoint(
          const Offset(17.6, 6.9),
          radius: const Radius.circular(6.4),
        )
        ..arcToPoint(const Offset(18, 15.5), radius: const Radius.circular(4.4))
        ..close(),
      p,
    );
    for (final x in const [8.2, 12.4, 16.6]) {
      canvas.drawLine(Offset(x, 18.4), Offset(x - 1.4, 22), p);
    }
  }

  @override
  bool shouldRepaint(_RainPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Dock
// ---------------------------------------------------------------------------

/// Every app has the same room; the one opened last is lit and underlined.
class _SkylineDock extends StatelessWidget {
  const _SkylineDock({this.vertical = false});

  /// Standing, with the light beside the app instead of under it.
  final bool vertical;

  static const _slots = [
    'nav',
    'music',
    'video',
    'phone',
    'radio',
    'connect',
    'settings',
  ];

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(context);
    return _GlowPanel(
      reach: 0.9,
      child: ValueListenableBuilder(
        valueListenable: activeDockSlot,
        builder: (context, active, _) => Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final slot in _slots.map(slotById)) ...[
              _item(
                look,
                label: slot.label,
                icon: slot.lineIcon,
                glyph: switch (slot.id) {
                  'music' => _Glyph.notes,
                  'video' => _Glyph.video,
                  _ => null,
                },
                active: active == slot.id,
                // The launcher's own settings: there is no other button here.
                onTap: slot.id == 'settings'
                    ? () => showSettingsSheet(context)
                    : () => DockButton.open(context, slot),
                onLongPress: slot.id == 'settings'
                    ? null
                    : () => DockButton.assign(context, slot),
              ),
              if (!vertical)
                Center(
                  child: Container(
                    width: 1,
                    height: 24,
                    color: look.ink.withValues(alpha: 0.12),
                  ),
                ),
            ],
            _item(
              look,
              label: 'Apps',
              glyph: _Glyph.grid,
              onTap: () => _open(context, const AppsScreen()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(
    CockpitLook look, {
    required String label,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    IconData? icon,
    _Glyph? glyph,
    bool active = false,
  }) {
    final ink = active ? look.accent : look.ink;
    final picture = glyph == null
        ? Icon(icon, size: 22, color: ink)
        : _GlyphIcon(glyph, size: 22, color: ink);
    final name = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _text(vertical ? 9.5 : 10.5, FontWeight.w500, ink),
    );
    final light = Container(
      width: vertical ? 2.6 : 48,
      height: vertical ? 30 : 2.6,
      decoration: BoxDecoration(
        color: look.accent,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [
          BoxShadow(color: look.accent.withValues(alpha: 0.6), blurRadius: 6),
        ],
      ),
    );
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(_GlowPanel.radius),
        onTap: onTap,
        onLongPress: onLongPress,
        child: vertical
            ? Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [picture, const SizedBox(height: 3), name],
                  ),
                  if (active) Positioned(left: 1, child: light),
                ],
              )
            : Column(
                children: [
                  const SizedBox(height: 6),
                  picture,
                  const SizedBox(height: 3),
                  name,
                  const SizedBox(height: 5),
                  if (active) light,
                ],
              ),
      ),
    );
  }
}
