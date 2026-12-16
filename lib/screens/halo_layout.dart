import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../widgets/song_art.dart';

import '../services/drive_tracker.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/weather_service.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import '../widgets/dock.dart';
import '../widgets/home_cards.dart';
import 'home_car.dart';

/// "Halo" layout: a big glowing speed dial in the centre over a curved
/// horizon, weather on the left, trip stats on the right.
class HaloBody extends StatelessWidget {
  const HaloBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _HorizonPainter(night: night)),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: StreamBuilder<NavInfo>(
                stream: NativeBridge.nav,
                builder: (context, snap) => snap.data?.active == true
                    ? Center(child: NextTurnCard(nav: snap.data!))
                    : const _HaloWeather(),
              ),
            ),
            Expanded(flex: 5, child: _HaloDial(night: night)),
            const Expanded(flex: 3, child: _HaloStats()),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _HaloDial extends StatelessWidget {
  const _HaloDial({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final limit = DriveTracker.instance.activeLimit;
        final over = drive.overLimit;
        if (drive.permissionDenied) {
          return Center(
            child: TextButton.icon(
              onPressed: Geolocator.openAppSettings,
              icon: const Icon(Icons.location_off_rounded),
              label: const Text('Allow location to show speed'),
            ),
          );
        }
        return Stack(
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: drive.speedKmh),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, speed, _) => CustomPaint(
                  painter: GaugePainter(
                    speed: Units.show(speed),
                    limit: Units.show(limit),
                    over: over,
                    dark: night,
                    strokeFactor: 0.055,
                    arcColor: speedArcColor(drive),
                  ),
                  child: Align(
                    alignment: const Alignment(0, -0.08),
                    child: FractionallySizedBox(
                      heightFactor: 0.42,
                      child: FittedBox(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Units.speedNumber(speed),
                              style: t.displayLarge?.copyWith(
                                fontSize: 96,
                                fontWeight: FontWeight.w800,
                                height: 1,
                                color: over ? alertRed : null,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              Units.speedUnit.toUpperCase(),
                              style: t.titleMedium?.copyWith(
                                letterSpacing: 3,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The car sits in the open bottom of the dial, on the horizon.
            Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                widthFactor: 0.62,
                heightFactor: 0.3,
                child: HomeCar(night: night),
              ),
            ),
            if (limit > 0)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: LimitSign(limit: limit, active: over),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HaloWeather extends StatelessWidget {
  const _HaloWeather();

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final (icon, label) = w.condition;
        return Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 44, color: accent),
                  const SizedBox(width: 10),
                  Icon(Icons.near_me_rounded, size: 14, color: muted),
                  const SizedBox(width: 4),
                  Text('Here', style: t.labelLarge?.copyWith(color: muted)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                w.temp == null ? '--°' : '${w.temp!.round()}°',
                style: t.displayLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
              if (w.high != null)
                Text(
                  '${w.high!.round()}° / ${w.low!.round()}°',
                  style: t.titleMedium?.copyWith(color: muted),
                ),
              const SizedBox(height: 4),
              Text(
                label,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HaloStats extends StatelessWidget {
  const _HaloStats();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final mins = drive.driveTime.inMinutes;
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _HaloStat(
                'Trip',
                Units.show(drive.tripKm).toStringAsFixed(1),
                Units.distanceUnit,
              ),
              const SizedBox(height: 18),
              _HaloStat(
                'Drive',
                mins >= 60
                    ? '${mins ~/ 60}:${(mins % 60).toString().padLeft(2, '0')}'
                    : '$mins',
                mins >= 60 ? 'h' : 'min',
              ),
              const SizedBox(height: 18),
              _HaloStat('Heading', drive.headingLabel, ''),
            ],
          ),
        );
      },
    );
  }
}

class _HaloStat extends StatelessWidget {
  const _HaloStat(this.label, this.value, this.unit);

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label.toUpperCase(),
          style: t.labelMedium?.copyWith(letterSpacing: 1.6, color: muted),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: t.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (unit.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(unit, style: t.titleSmall?.copyWith(color: muted)),
            ],
          ],
        ),
      ],
    );
  }
}

/// Wide, shallow orange arc across the screen, like light on the horizon,
/// with a soft glow on the "road" below it.
class _HorizonPainter extends CustomPainter {
  _HorizonPainter({required this.night}) : tint = accent;

  final bool night;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final y = h * 0.86;
    final path = Path()
      ..moveTo(-w * 0.05, y + h * 0.06)
      ..quadraticBezierTo(w / 2, y - h * 0.10, w * 1.05, y + h * 0.06);
    final bounds = Rect.fromLTWH(0, 0, w, h);
    final fade = LinearGradient(
      colors: [
        tint.withValues(alpha: 0),
        tint,
        tint,
        tint.withValues(alpha: 0),
      ],
      stops: const [0.02, 0.35, 0.65, 0.98],
    ).createShader(bounds);

    // Glow under the line (the road catching the light).
    final below = Path.from(path)
      ..lineTo(w * 1.05, h)
      ..lineTo(-w * 0.05, h)
      ..close();
    canvas.drawPath(
      below,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.75),
          radius: 0.9,
          colors: [
            tint.withValues(alpha: night ? 0.16 : 0.10),
            tint.withValues(alpha: 0),
          ],
        ).createShader(bounds),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..shader = fade
        ..color = Colors.white.withValues(alpha: night ? 0.6 : 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = fade,
    );
  }

  @override
  bool shouldRepaint(_HorizonPainter old) =>
      old.night != night || old.tint != tint;
}

// ---------------------------------------------------------------------------
// Dock with the music player built in
// ---------------------------------------------------------------------------

class HaloDock extends StatelessWidget {
  const HaloDock({super.key});

  @override
  Widget build(BuildContext context) {
    return DashCard(
      padding: 6,
      child: ListenableBuilder(
        listenable: Listenable.merge([AppSettings.instance, activeDockSlot]),
        builder: (context, _) => Row(
          children: [
            Expanded(child: DockButton(slot: slotById('nav'))),
            Expanded(child: DockButton(slot: slotById('music'))),
            Expanded(child: DockButton(slot: slotById('phone'))),
            const Expanded(flex: 4, child: _MiniPlayer()),
            Expanded(child: DockButton(slot: slotById('radio'))),
            const Expanded(child: AppsDockTile()),
            Expanded(child: DockButton(slot: slotById('settings'))),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<NowPlaying>(
      stream: NativeBridge.nowPlaying,
      builder: (context, snap) {
        final np = snap.data ?? const NowPlaying(access: true);
        final t = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        if (!np.access) {
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: NativeBridge.openNotificationAccess,
            child: const Center(child: Text('Tap to allow now-playing access')),
          );
        }
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: np.active
                    ? NativeBridge.openMediaApp
                    : () {
                        final pkg = AppSettings.instance.dockApp('music');
                        if (pkg != null) NativeBridge.launch(pkg);
                      },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 56,
                    child:
                        songArt(np) ??
                        ColoredBox(
                          color: accent.withValues(alpha: 0.2),
                          child: Icon(Icons.music_note_rounded, color: accent),
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      np.active && np.title.isNotEmpty
                          ? np.title
                          : 'Nothing playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      np.active ? np.artist : 'Tap the cover to open music',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    MediaProgress(np: np),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => NativeBridge.mediaCommand('previous'),
              ),
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                ),
                icon: Icon(
                  np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: () =>
                    NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => NativeBridge.mediaCommand('next'),
              ),
            ],
          ),
        );
      },
    );
  }
}
