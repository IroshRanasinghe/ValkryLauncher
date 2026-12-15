// Premium layouts chosen from the preview page: Showroom, Twin dials,
// City lights and Glass trio.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../services/car_link.dart';
import '../services/drive_tracker.dart';
import '../services/settings.dart';
import '../services/weather_service.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import '../widgets/home_cards.dart';
import '../widgets/live_map.dart';
import 'new_layouts.dart';
import 'settings_sheet.dart';

// ===========================================================================
// Shared pieces
// ===========================================================================

/// The car on its reflective floor, scaled to fit; long-press to change it.
class _Stage extends StatelessWidget {
  const _Stage({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onLongPress: () => showCarSheet(context),
    child: FittedBox(
      child: SizedBox(
        width: 1000,
        child: ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (_, _) =>
              CarStage(color: AppSettings.instance.carColor, night: night),
        ),
      ),
    ),
  );
}

/// Soft round light, used under the car and behind the dials.
class _Glow extends StatelessWidget {
  const _Glow({required this.color, this.strength = 0.35});

  final Color color;
  final double strength;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: strength),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    ),
  );
}

/// Weather as one quiet line: icon, temperature, condition.
class _WeatherLine extends StatelessWidget {
  const _WeatherLine();

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final (icon, label) = w.condition;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: accent, size: 26),
            const SizedBox(width: 8),
            Text(
              w.temp == null ? '--°' : '${w.temp!.round()}°',
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            Text(label, style: t.titleSmall),
          ],
        );
      },
    );
  }
}

// ===========================================================================
// Showroom: the car under a spotlight on a shiny floor.
// ===========================================================================

class ShowroomBody extends StatelessWidget {
  const ShowroomBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final panelW = math.min(w * 0.23, 300.0);
        return Stack(
          children: [
            Positioned.fill(
              child: ListenableBuilder(
                listenable: AppSettings.instance,
                builder: (_, _) => CustomPaint(
                  painter: _SpotlightPainter(color: accent, night: night),
                ),
              ),
            ),
            Positioned(
              left: w * 0.2,
              right: w * 0.2,
              top: 0,
              bottom: h * 0.08,
              child: _Stage(night: night),
            ),
            const Positioned(top: 4, right: 4, child: _WeatherLine()),
            Positioned(
              left: 0,
              bottom: 0,
              width: panelW,
              height: math.min(h * 0.46, 170),
              child: const SpeedTile(bar: true),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              width: panelW,
              height: math.min(h * 0.46, 170),
              child: const TurnTile(),
            ),
          ],
        );
      },
    );
  }
}

/// A cone of light from above and a lit patch of floor under the car.
class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter({required this.color, required this.night});

  final Color color;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final light = night ? Colors.white : color;
    // Cone
    final cone = Path()
      ..moveTo(w * 0.44, -10)
      ..lineTo(w * 0.56, -10)
      ..lineTo(w * 0.78, h * 0.8)
      ..lineTo(w * 0.22, h * 0.8)
      ..close();
    canvas.drawPath(
      cone,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            light.withValues(alpha: night ? 0.10 : 0.08),
            light.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    // Floor
    final floor = Rect.fromCenter(
      center: Offset(w / 2, h * 0.8),
      width: w * 0.72,
      height: h * 0.32,
    );
    canvas.drawOval(
      floor,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
        ).createShader(floor),
    );
    // Horizon line where the floor meets the wall
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.74, w, 1),
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            (night ? Colors.white : Colors.black).withValues(alpha: 0.12),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, 1)),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.color != color || old.night != night;
}

// ===========================================================================
// Twin dials: speed and hybrid battery dials with the car between them.
// ===========================================================================

class TwinDialsBody extends StatelessWidget {
  const TwinDialsBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final link = CarLink.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, link, AppSettings.instance]),
      builder: (context, _) {
        final limit = drive.activeLimit;
        final soc = link.soc;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: _Dial(
                value: drive.speedKmh,
                max: 180,
                text: drive.speedKmh.round().toString(),
                unit: 'km/h',
                label: limit > 0 ? 'Limit $limit' : drive.headingLabel,
                alert: drive.overLimit,
              ),
            ),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  const SizedBox(height: 4),
                  _chips(context, drive),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _Glow(color: accent, strength: 0.22),
                        ),
                        Positioned.fill(child: _Stage(night: night)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 76, child: MiniMusicCard()),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              // The hybrid battery when the car link reports it, otherwise
              // the trip's average speed.
              child: soc != null
                  ? _Dial(
                      value: soc,
                      max: 100,
                      text: '${soc.round()}%',
                      unit: 'Hybrid battery',
                      label: link.state == LinkState.connected
                          ? 'Car link'
                          : '',
                    )
                  : _Dial(
                      value: drive.avgSpeedKmh,
                      max: 120,
                      text: drive.avgSpeedKmh.round().toString(),
                      unit: 'Average km/h',
                      label: '${drive.tripKm.toStringAsFixed(1)} km trip',
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _chips(BuildContext context, DriveTracker drive) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget chip(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 6),
          Text(text, style: t.titleSmall?.copyWith(color: muted)),
        ],
      ),
    );
    final w = WeatherService.instance;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        children: [
          chip(w.condition.$1, w.temp == null ? '--°' : '${w.temp!.round()}°'),
          chip(Icons.route_rounded, '${drive.tripKm.toStringAsFixed(1)} km'),
          chip(Icons.schedule_rounded, '${drive.driveTime.inMinutes} min'),
        ],
      ),
    );
  }
}

/// Round 270° dial with ticks and a glowing arc.
class _Dial extends StatelessWidget {
  const _Dial({
    required this.value,
    required this.max,
    required this.text,
    required this.unit,
    required this.label,
    this.alert = false,
  });

  final double value;
  final double max;
  final String text;
  final String unit;
  final String label;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final color = alert ? alertRed : accent;
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Glow(color: color, strength: 0.25),
            TweenAnimationBuilder<double>(
              tween: Tween(end: (value / max).clamp(0, 1)),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, f, _) => CustomPaint(
                painter: _DialPainter(
                  fraction: f,
                  color: color,
                  track: muted.withValues(alpha: 0.18),
                  tick: muted.withValues(alpha: 0.45),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(36),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: t.displayLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1,
                        color: alert ? alertRed : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(unit, style: t.titleMedium?.copyWith(color: muted)),
                    if (label.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        label.toUpperCase(),
                        style: t.labelMedium?.copyWith(
                          color: muted,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.tick,
  });

  final double fraction;
  final Color color;
  final Color track;
  final Color tick;

  static const _start = math.pi * 135 / 180;
  static const _sweep = math.pi * 270 / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final stroke = r * 0.075;
    final arcRect = Rect.fromCircle(center: c, radius: r * 0.82);

    // Ticks around the outside
    for (var i = 0; i <= 27; i++) {
      final a = _start + _sweep * i / 27;
      final d = Offset(math.cos(a), math.sin(a));
      final major = i % 3 == 0;
      canvas.drawLine(
        c + d * r,
        c + d * (r - (major ? r * 0.07 : r * 0.04)),
        Paint()
          ..color = tick
          ..strokeWidth = major ? 2 : 1
          ..strokeCap = StrokeCap.round,
      );
    }
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, _start, _sweep, false, base..color = track);
    if (fraction > 0.003) {
      final sweep = _sweep * fraction;
      canvas.drawArc(
        arcRect,
        _start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 1.8
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke),
      );
      canvas.drawArc(arcRect, _start, sweep, false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}

// ===========================================================================
// City lights: the car on a street in front of a lit skyline.
// ===========================================================================

class CityLightsBody extends StatelessWidget {
  const CityLightsBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final panelW = math.min(w * 0.2, 260.0);
        return Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: ListenableBuilder(
                  listenable: AppSettings.instance,
                  builder: (_, _) => CustomPaint(
                    painter: _CityPainter(night: night, accent: accent),
                  ),
                ),
              ),
            ),
            Positioned(
              left: w * 0.28,
              right: w * 0.28,
              top: h * 0.18,
              bottom: h * 0.2,
              child: _Stage(night: night),
            ),
            const Positioned(top: 12, right: 16, child: _WeatherLine()),
            Positioned(
              left: 12,
              top: h * 0.2,
              width: panelW,
              height: h * 0.5,
              child: const _Frosted(child: SpeedTile()),
            ),
            Positioned(
              right: 12,
              top: h * 0.2,
              width: panelW,
              height: h * 0.5,
              child: const _Frosted(child: TurnTile()),
            ),
            Positioned(
              left: w * 0.3,
              right: w * 0.3,
              bottom: 10,
              height: 72,
              child: const _Frosted(child: MiniMusicCard()),
            ),
          ],
        );
      },
    );
  }
}

/// Sky, two rows of buildings with lit windows, and the street.
class _CityPainter extends CustomPainter {
  _CityPainter({required this.night, required this.accent});

  final bool night;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ground = h * 0.74;
    final sky = night
        ? [const Color(0xFF16213A), const Color(0xFF070A12)]
        : [const Color(0xFFF2B98A), const Color(0xFF7A8CB8)];
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night ? sky : sky.reversed.toList(),
        ).createShader(Offset.zero & size),
    );
    final far = night ? const Color(0xFF141B2B) : const Color(0xFF5B6684);
    final near = night ? const Color(0xFF0C111C) : const Color(0xFF3F4863);
    final lit = night ? const Color(0xFFFFC67A) : const Color(0xFFFFE6B8);
    _row(canvas, w, ground, h * 0.5, far, lit, 0.32, 3);
    _row(canvas, w, ground, h * 0.38, near, lit, night ? 0.42 : 0.18, 7);

    // Street
    final street = Rect.fromLTWH(0, ground, w, h - ground);
    canvas.drawRect(
      street,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night
              ? [const Color(0xFF151A24), const Color(0xFF07090D)]
              : [const Color(0xFF4A505E), const Color(0xFF2C3039)],
        ).createShader(street),
    );
    // Light pooled on the street under the car
    final pool = Rect.fromCenter(
      center: Offset(w / 2, ground + (h - ground) * 0.25),
      width: w * 0.6,
      height: (h - ground) * 1.1,
    );
    canvas.drawOval(
      pool,
      Paint()
        ..shader = RadialGradient(
          colors: [accent.withValues(alpha: 0.35), accent.withValues(alpha: 0)],
        ).createShader(pool),
    );
  }

  /// One row of buildings; [seed] keeps the skyline the same every frame.
  void _row(
    Canvas canvas,
    double w,
    double ground,
    double maxH,
    Color body,
    Color lit,
    double litShare,
    int seed,
  ) {
    final rnd = math.Random(seed);
    final win = Paint()..color = lit;
    var x = -10.0;
    while (x < w) {
      final bw = 36 + rnd.nextDouble() * 50;
      final bh = maxH * (0.35 + rnd.nextDouble() * 0.65);
      final top = ground - bh;
      canvas.drawRect(Rect.fromLTWH(x, top, bw, bh), Paint()..color = body);
      for (var wy = top + 10; wy < ground - 10; wy += 15) {
        for (var wx = x + 7; wx < x + bw - 9; wx += 11) {
          if (rnd.nextDouble() < litShare) {
            win.color = lit.withValues(alpha: 0.45 + rnd.nextDouble() * 0.5);
            canvas.drawRect(Rect.fromLTWH(wx, wy, 4, 6), win);
          }
        }
      }
      x += bw + 3;
    }
  }

  @override
  bool shouldRepaint(_CityPainter old) =>
      old.night != night || old.accent != accent;
}

// ===========================================================================
// Glass trio: map, car and music as three tall frosted cards.
// ===========================================================================

class GlassTrioBody extends StatelessWidget {
  const GlassTrioBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Positioned.fill(child: MapCard(night: night)),
                Positioned(
                  top: 10,
                  left: 10,
                  child: TurnOverlay(width: box.maxWidth - 20),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(child: _CarPanel(night: night)),
        const SizedBox(width: 14),
        const Expanded(child: _TallMusic()),
      ],
    );
  }
}

/// The car on a lit stand with speed and battery (or trip) under it.
class _CarPanel extends StatelessWidget {
  const _CarPanel({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final link = CarLink.instance;
    return DashCard(
      child: ListenableBuilder(
        listenable: Listenable.merge([drive, link]),
        builder: (context, _) {
          final t = Theme.of(context).textTheme;
          final muted = Theme.of(context).colorScheme.onSurfaceVariant;
          final soc = link.soc;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardLabel(
                AppSettings.instance.carPhoto != null
                    ? 'Your Aqua'
                    : 'Your car',
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _Glow(color: accent, strength: 0.28),
                    ),
                    Positioned.fill(child: _Stage(night: night)),
                  ],
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          drive.speedKmh.round().toString(),
                          style: t.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1,
                            color: drive.overLimit ? alertRed : null,
                          ),
                        ),
                        Text(
                          'km/h',
                          style: t.bodySmall?.copyWith(color: muted),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        soc != null
                            ? '${soc.round()}%'
                            : '${drive.tripKm.toStringAsFixed(1)} km',
                        style: t.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        soc != null ? 'Hybrid battery' : 'This trip',
                        style: t.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Now playing with a big cover on top.
class _TallMusic extends StatelessWidget {
  const _TallMusic();

  @override
  Widget build(BuildContext context) => musicStream((context, np) {
    final t = Theme.of(context).textTheme;
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardLabel('Now playing'),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: songCover(np, math.min(box.maxWidth, box.maxHeight)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            np.active && np.title.isNotEmpty ? np.title : 'Nothing playing',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            np.active ? np.artist : 'Tap the cover to open music',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodySmall,
          ),
          const SizedBox(height: 4),
          MediaProgress(np: np),
          const SizedBox(height: 4),
          Center(child: playButton(np, 48)),
        ],
      ),
    );
  });
}

/// Blurs what is behind a card so text stays easy to read over a busy picture.
class _Frosted extends StatelessWidget {
  const _Frosted({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.45),
        ),
        child: child,
      ),
    ),
  );
}
