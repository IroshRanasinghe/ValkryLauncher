import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/drive_tracker.dart';
import '../services/more_bridge.dart';
import '../services/native_bridge.dart';
import '../services/nearby.dart';
import '../services/settings.dart';
import '../services/weather_service.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import '../widgets/home_cards.dart';
import '../widgets/place_search.dart';
import 'expressways_screen.dart';
import 'home_car.dart';
import 'nearby_screen.dart';
import 'settings_screen.dart';

// ===========================================================================
// Calm: one big speed number, the next turn, the car. Nothing else.
// ===========================================================================

class CalmBody extends StatelessWidget {
  const CalmBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(flex: 4, child: _CalmSpeed()),
        Expanded(
          flex: 6,
          child: Column(
            children: [
              StreamBuilder<NavInfo>(
                stream: NativeBridge.nav,
                builder: (context, snap) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: snap.data?.active == true
                      ? NextTurnCard(nav: snap.data!, big: true)
                      : const _CalmWeather(),
                ),
              ),
              Expanded(child: HomeCar(night: night)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CalmSpeed extends StatelessWidget {
  const _CalmSpeed();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final limit = DriveTracker.instance.activeLimit;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    child: Text(
                      Units.speedNumber(drive.shownKmh),
                      style: t.displayLarge?.copyWith(
                        fontSize: 190,
                        fontWeight: FontWeight.w300,
                        height: 1,
                        color: drive.overLimit ? alertRed : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                if (limit > 0)
                  Transform.scale(
                    scale: 1.6,
                    child: LimitSign(limit: limit, active: drive.overLimit),
                  ),
              ],
            ),
            Text(
              Units.speedUnit,
              style: t.headlineSmall?.copyWith(color: muted, letterSpacing: 2),
            ),
            const SizedBox(height: 24),
            Text(
              '${Units.distance(drive.tripKm)}   ·   '
              '${drive.driveTime.inMinutes} min   ·   ${drive.headingLabel}',
              style: t.titleMedium?.copyWith(color: muted),
            ),
          ],
        );
      },
    );
  }
}

class _CalmWeather extends StatelessWidget {
  const _CalmWeather();

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final icon = w.condition.$1;
        return Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accent, size: 34),
              const SizedBox(width: 10),
              Text(
                w.temp == null ? '--°' : '${w.temp!.round()}°',
                style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  w.conditionAndPlace,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// Dashboard: infotainment style — "Where to?", next turn, music, speed.
// ===========================================================================

class DashboardBody extends StatelessWidget {
  const DashboardBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WhereToCard(expressways: true),
              const SizedBox(height: 14),
              StreamBuilder<NavInfo>(
                stream: NativeBridge.nav,
                builder: (context, snap) => snap.data?.active == true
                    ? NextTurnCard(nav: snap.data!)
                    : const WeatherCard(compact: true),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 6,
          child: Column(
            children: [
              const MusicCard(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: HomeCar(night: night),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(flex: 3, child: SpeedCard()),
      ],
    );
  }
}

/// Quick destinations: the saved Home and Work, or places nearby.
class WhereToCard extends StatelessWidget {
  const WhereToCard({super.key, this.expressways = false});

  /// Adds a button for the list of expressway entrances and exits.
  final bool expressways;

  static const _places = [
    (PlaceKind.fuel, Icons.local_gas_station_rounded),
    (PlaceKind.parking, Icons.local_parking_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SearchBar(),
          const SizedBox(height: 4),
          Row(
            children: [
              _button(
                context,
                'Home',
                Icons.home_rounded,
                () => _goSaved(context, AppSettings.instance.homeAddress),
              ),
              _button(
                context,
                'Work',
                Icons.work_rounded,
                () => _goSaved(context, AppSettings.instance.workAddress),
              ),
              for (final (kind, icon) in _places)
                _button(
                  context,
                  kind.label,
                  icon,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => NearbyScreen(kind: kind),
                    ),
                  ),
                ),
              if (expressways)
                _button(
                  context,
                  'Highway',
                  Icons.signpost_rounded,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const ExpresswaysScreen(),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _button(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onTap,
  ) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            CircleAvatar(
              radius: expressways ? 23 : 26,
              backgroundColor: accent.withValues(alpha: 0.15),
              child: Icon(icon, color: accent, size: expressways ? 26 : 28),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Navigates to a saved address, or opens its setting when there is none.
  static Future<void> _goSaved(BuildContext context, String address) async {
    if (address.isEmpty) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              const SettingsScreen(section: SettingsSection.driving),
        ),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = AppSettings.instance.dockApp('nav');
    final ok = await More.navigate(
      address,
      package: nav == null || nav.startsWith('builtin:') ? null : nav,
    );
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No navigation app could be opened')),
      );
    }
  }
}

/// "Where to?" as a search box: tap to type a place.
class _SearchBar extends StatelessWidget {
  const _SearchBar();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.onSurface.withValues(alpha: 0.07),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => searchPlace(context),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(Icons.search_rounded, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Where to?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Sport: segmented bar gauge that goes green → yellow → red, big italic
// speed, stat tiles and the car.
// ===========================================================================

class SportBody extends StatelessWidget {
  const SportBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 5, child: _SportGauge(night: night)),
        const SizedBox(width: 14),
        Expanded(
          flex: 6,
          child: Column(
            children: [
              const _SportStats(),
              Expanded(child: HomeCar(night: night)),
            ],
          ),
        ),
      ],
    );
  }
}

class _SportGauge extends StatelessWidget {
  const _SportGauge({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final limit = DriveTracker.instance.activeLimit;
        return TweenAnimationBuilder<double>(
          tween: Tween(end: drive.shownKmh),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
          builder: (context, speed, _) => CustomPaint(
            painter: _SegmentGaugePainter(
              speed: Units.show(speed),
              limit: Units.show(limit),
              dark: night,
            ),
            child: Center(
              child: FractionallySizedBox(
                heightFactor: 0.4,
                child: FittedBox(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        Units.speedNumber(speed),
                        style: t.displayLarge?.copyWith(
                          fontSize: 110,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          height: 1,
                          color: drive.overLimit ? alertRed : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        Units.speedUnit.toUpperCase(),
                        style: t.titleMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                          letterSpacing: 4,
                          fontWeight: FontWeight.w700,
                        ),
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

class _SegmentGaugePainter extends CustomPainter {
  _SegmentGaugePainter({
    required this.speed,
    required this.limit,
    required this.dark,
  });

  final double speed;
  final double limit;
  final bool dark;

  final double _max = Units.dialMax(200);
  static const _segments = 40;
  static const _start = math.pi * 140 / 180;
  static const _sweep = math.pi * 260 / 180;

  static Color _segColor(double frac) {
    if (frac < 0.5) {
      return Color.lerp(steadyGreen, const Color(0xFFFFC400), frac / 0.5)!;
    }
    return Color.lerp(const Color(0xFFFFC400), alertRed, (frac - 0.5) / 0.5)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - 8;
    final c = size.center(Offset.zero);
    final lit = (speed / _max * _segments).clamp(0, _segments.toDouble());
    final off = (dark ? Colors.white : Colors.black).withValues(alpha: 0.08);
    final gap = _sweep / _segments * 0.28;
    final seg = _sweep / _segments - gap;
    final rect = Rect.fromCircle(center: c, radius: r - r * 0.07);

    for (var i = 0; i < _segments; i++) {
      final frac = i / (_segments - 1);
      final on = i < lit;
      final a = _start + i * (seg + gap);
      final color = on ? _segColor(frac) : off;
      if (on) {
        canvas.drawArc(
          rect,
          a,
          seg,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.16
            ..color = color.withValues(alpha: 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
        );
      }
      canvas.drawArc(
        rect,
        a,
        seg,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.13
          ..color = color,
      );
    }

    // Limit tick
    if (limit > 0) {
      final a = _start + _sweep * (limit.clamp(0, _max) / _max);
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + d * (r * 0.78),
        c + d * (r * 1.0),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }

    // Labels
    final style = TextStyle(
      color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.5),
      fontSize: math.max(10, r * 0.07),
      fontWeight: FontWeight.w700,
      fontStyle: FontStyle.italic,
    );
    for (var v = 0; v <= _max; v += 40) {
      final a = _start + _sweep * v / _max;
      final p = c + Offset(math.cos(a), math.sin(a)) * (r * 0.68);
      final tp = TextPainter(
        text: TextSpan(text: '$v', style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_SegmentGaugePainter old) =>
      old.speed != speed ||
      old.limit != limit ||
      old.dark != dark ||
      old._max != _max;
}

class _SportStats extends StatelessWidget {
  const _SportStats();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, w]),
      builder: (context, _) => Row(
        children: [
          _tile(context, 'Trip', Units.distance(drive.tripKm)),
          _tile(context, 'Drive', '${drive.driveTime.inMinutes} min'),
          _tile(context, 'Heading', drive.headingLabel),
          _tile(
            context,
            'Outside',
            w.temp == null ? '--°' : '${w.temp!.round()}°',
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, String label, String value) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: DashCard(
          padding: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardLabel(label),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
