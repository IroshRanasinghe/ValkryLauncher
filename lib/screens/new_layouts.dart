// Seven layouts chosen from the layout studio: Minimal, Carousel, Car beside
// map, Parked, Side rail, Ribbon and Apps home.
import 'dart:async';
import '../widgets/song_art.dart';

import 'package:flutter/material.dart';

import '../services/drive_tracker.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/weather_service.dart';
import '../widgets/dash_card.dart';
import '../widgets/dock.dart';
import '../widgets/home_cards.dart';
import '../widgets/live_map.dart';
import 'home_car.dart';
import 'more_layouts.dart';

// ===========================================================================
// Shared pieces
// ===========================================================================

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Rebuilds every 5 seconds with the current time.
class _Clock extends StatefulWidget {
  const _Clock({required this.builder});

  final Widget Function(BuildContext, DateTime) builder;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _timer;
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

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

String _hm(DateTime t) =>
    '${(t.hour % 12 == 0 ? 12 : t.hour % 12)}:${t.minute.toString().padLeft(2, '0')}';

/// Speed number in a card: label, big figure, limit or trip underneath.
class SpeedTile extends StatelessWidget {
  const SpeedTile({super.key, this.bar = false});

  /// Show a thin bar under the number that fills with speed.
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final limit = drive.activeLimit;
        return DashCard(
          padding: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const CardLabel('Speed'),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        drive.speedKmh.round().toString(),
                        style: t.displayLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1,
                          color: drive.overLimit ? alertRed : null,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'km/h',
                        style: t.titleMedium?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
              ),
              if (bar)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (drive.speedKmh / 160).clamp(0, 1),
                    minHeight: 5,
                    color: drive.overLimit ? alertRed : accent,
                    backgroundColor: muted.withValues(alpha: 0.2),
                  ),
                ),
              Text(
                limit > 0
                    ? 'Limit $limit'
                    : '${drive.tripKm.toStringAsFixed(1)} km · ${drive.headingLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodyMedium?.copyWith(color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Small card with a label, a value and a line under it.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.sub,
    this.icon,
  });

  final String label;
  final String value;
  final String? sub;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return DashCard(
      padding: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CardLabel(label),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: accent, size: 30),
                  const SizedBox(width: 8),
                ],
                Text(
                  value,
                  style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          if (sub != null)
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.bodySmall?.copyWith(color: muted),
            ),
        ],
      ),
    );
  }
}

/// Song cover, or an accent-tinted note when there is no cover.
Widget songCover(NowPlaying np, double size) => GestureDetector(
  onTap: np.active ? NativeBridge.openMediaApp : _openDockMusic,
  child: ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.16),
    child: SizedBox.square(
      dimension: size,
      child:
          songArt(np) ??
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.5),
                  accent.withValues(alpha: 0.12),
                ],
              ),
            ),
            child: Icon(
              Icons.music_note_rounded,
              size: size * 0.45,
              color: accent,
            ),
          ),
    ),
  ),
);

void _openDockMusic() {
  final pkg = AppSettings.instance.dockApp('music');
  if (pkg != null) NativeBridge.launch(pkg);
}

Widget playButton(NowPlaying np, double size) => IconButton.filled(
  iconSize: size * 0.58,
  style: IconButton.styleFrom(
    backgroundColor: accent,
    foregroundColor: Colors.white,
    fixedSize: Size(size, size),
  ),
  icon: Icon(np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
  onPressed: () => NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
);

Widget musicStream(Widget Function(BuildContext, NowPlaying) builder) =>
    StreamBuilder<NowPlaying>(
      stream: NativeBridge.nowPlaying,
      builder: (context, snap) {
        final np = snap.data ?? const NowPlaying(access: true);
        if (!np.access) return const MusicCard();
        return builder(context, np);
      },
    );

/// Large now-playing card: the cover grows with the space it gets.
class BigMusicCard extends StatelessWidget {
  const BigMusicCard({super.key});

  @override
  Widget build(BuildContext context) => musicStream((context, np) {
    final t = Theme.of(context).textTheme;
    final source = NativeBridge.findApp(np.package)?.label;
    return DashCard(
      padding: 16,
      child: LayoutBuilder(
        builder: (context, box) {
          final side = (box.maxHeight - 70).clamp(48.0, box.maxWidth * 0.45);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  children: [
                    songCover(np, side),
                    const SizedBox(width: 16),
                    Expanded(
                      // Shrinks the words to fit when the card is short.
                      child: LayoutBuilder(
                        builder: (context, words) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: words.maxWidth,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CardLabel(
                                  np.active && source != null
                                      ? source
                                      : 'Now playing',
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  np.active && np.title.isNotEmpty
                                      ? np.title
                                      : 'Nothing playing',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    height: 1.1,
                                  ),
                                ),
                                Text(
                                  np.active
                                      ? np.artist
                                      : 'Tap the cover to open music',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.titleSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: MediaProgress(np: np)),
                  IconButton(
                    iconSize: 30,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => NativeBridge.mediaCommand('previous'),
                  ),
                  playButton(np, 50),
                  IconButton(
                    iconSize: 30,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => NativeBridge.mediaCommand('next'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  });
}

/// One-line music: cover, title and play, for short tiles.
class MiniMusicCard extends StatelessWidget {
  const MiniMusicCard({super.key});

  @override
  Widget build(BuildContext context) => musicStream((context, np) {
    final t = Theme.of(context).textTheme;
    return DashCard(
      padding: 12,
      child: Row(
        children: [
          songCover(np, 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  np.active && np.title.isNotEmpty
                      ? np.title
                      : 'Nothing playing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  np.active ? np.artist : 'Tap to open music',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          playButton(np, 46),
        ],
      ),
    );
  });
}

/// The next turn while navigating; otherwise quick destinations.
class _NavPanel extends StatelessWidget {
  const _NavPanel({this.big = false});

  final bool big;

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: snap.data?.active == true
          ? NextTurnCard(key: const ValueKey('turn'), nav: snap.data!, big: big)
          : const WhereToCard(key: ValueKey('where')),
    ),
  );
}

/// The next turn in a small tile, or the heading when not navigating.
class TurnTile extends StatelessWidget {
  const TurnTile({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) {
      final nav = snap.data;
      if (nav?.active == true) {
        return _StatTile(
          label: 'Next turn',
          value: nav!.title,
          sub: nav.text,
          icon: Icons.turn_left_rounded,
        );
      }
      return ListenableBuilder(
        listenable: DriveTracker.instance,
        builder: (context, _) => _StatTile(
          label: 'Heading',
          value: DriveTracker.instance.headingLabel,
          sub: '${DriveTracker.instance.driveTime.inMinutes} min driving',
          icon: Icons.explore_rounded,
        ),
      );
    },
  );
}

class WeatherTile extends StatelessWidget {
  const WeatherTile({super.key});

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final (icon, label) = w.condition;
        return _StatTile(
          label: 'Weather',
          value: w.temp == null ? '--°' : '${w.temp!.round()}°',
          sub: label,
          icon: icon,
        );
      },
    );
  }
}

class _TripTile extends StatelessWidget {
  const _TripTile();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: DriveTracker.instance,
    builder: (context, _) => _StatTile(
      label: 'Trip',
      value: '${DriveTracker.instance.tripKm.toStringAsFixed(1)} km',
      sub: '${DriveTracker.instance.driveTime.inMinutes} min',
    ),
  );
}

/// The user's car inside a card.
class _CarCard extends StatelessWidget {
  const _CarCard({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => DashCard(
    padding: 8,
    child: HomeCar(night: night, alignment: Alignment.center),
  );
}

/// The dock's apps as a grid of big buttons, plus the app drawer.
class _AppGrid extends StatelessWidget {
  const _AppGrid({required this.columns});

  final int columns;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([AppSettings.instance, activeDockSlot]),
    builder: (context, _) {
      final tiles = <Widget>[
        for (final slot in dockSlots) DockButton(slot: slot),
        const AppsDockTile(),
      ];
      final rows = <Widget>[];
      for (var i = 0; i < tiles.length; i += columns) {
        rows.add(
          Expanded(
            child: Row(
              children: [
                for (var j = i; j < i + columns; j++)
                  Expanded(
                    child: j < tiles.length
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Transform.scale(
                              scale: 1.25,
                              child: tiles[j],
                            ),
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        );
      }
      return DashCard(padding: 10, child: Column(children: rows));
    },
  );
}

/// Dock standing upright, for the side rail layout.
class VerticalDock extends StatelessWidget {
  const VerticalDock({super.key});

  @override
  Widget build(BuildContext context) => DashCard(
    padding: 6,
    child: ListenableBuilder(
      listenable: Listenable.merge([AppSettings.instance, activeDockSlot]),
      builder: (context, _) => Column(
        children: [
          for (final slot in dockSlots)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: DockButton(slot: slot),
              ),
            ),
          const Expanded(
            child: FittedBox(fit: BoxFit.scaleDown, child: AppsDockTile()),
          ),
        ],
      ),
    ),
  );
}

const _gap = SizedBox(width: 12, height: 12);

// ===========================================================================
// Minimal: a huge clock and the date, a small car, speed underneath.
// ===========================================================================

class MinimalBody extends StatelessWidget {
  const MinimalBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final w = WeatherService.instance;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: _Clock(
            builder: (context, now) => ListenableBuilder(
              listenable: Listenable.merge([w, DriveTracker.instance]),
              builder: (context, _) {
                final (icon, label) = w.condition;
                final drive = DriveTracker.instance;
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _hm(now),
                          style: t.displayLarge?.copyWith(
                            fontSize: 150,
                            fontWeight: FontWeight.w200,
                            height: 1,
                            letterSpacing: -4,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    Text(
                      '${_days[now.weekday - 1]} ${now.day} ${_months[now.month - 1]}',
                      style: t.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(icon, color: accent, size: 26),
                        const SizedBox(width: 8),
                        Text(
                          '${w.temp == null ? '--' : w.temp!.round()}°  $label',
                          style: t.titleMedium?.copyWith(color: muted),
                        ),
                        const SizedBox(width: 22),
                        Icon(Icons.speed_rounded, color: accent, size: 26),
                        const SizedBox(width: 8),
                        Text(
                          '${drive.speedKmh.round()} km/h',
                          style: t.titleMedium?.copyWith(
                            color: drive.overLimit ? alertRed : muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: HomeCar(night: night, alignment: Alignment.center),
        ),
      ],
    );
  }
}

// ===========================================================================
// Carousel: big cards to swipe through; the next ones peek in at the sides.
// ===========================================================================

class CarouselBody extends StatefulWidget {
  const CarouselBody({super.key, required this.night});

  final bool night;

  @override
  State<CarouselBody> createState() => _CarouselBodyState();
}

class _CarouselBodyState extends State<CarouselBody> {
  final _page = PageController(viewportFraction: 0.62, initialPage: 1);
  double _pos = 1;

  @override
  void initState() {
    super.initState();
    _page.addListener(() => setState(() => _pos = _page.page ?? _pos));
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      const _NavPanel(big: true),
      const BigMusicCard(),
      _CarCard(night: widget.night),
      const Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: SpeedTile(bar: true)),
          _gap,
          Expanded(child: WeatherTile()),
        ],
      ),
    ];
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: cards.length,
            // Swipes here move the cards, not the home-screen gestures.
            itemBuilder: (context, i) {
              final d = (i - _pos).abs().clamp(0.0, 1.0);
              return Opacity(
                opacity: 1 - d * 0.45,
                child: Transform.scale(
                  scale: 1 - d * 0.1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(child: cards[i]),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < cards.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: (_pos.round() == i) ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _pos.round() == i
                      ? accent
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// Car beside map: car, speed and trip on the left; navigation on the right.
// ===========================================================================

class CarBesideMapBody extends StatelessWidget {
  const CarBesideMapBody({super.key, required this.night});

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
              Expanded(flex: 5, child: _CarCard(night: night)),
              _gap,
              const Expanded(
                flex: 4,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: SpeedTile()),
                    _gap,
                    Expanded(child: _TripTile()),
                  ],
                ),
              ),
            ],
          ),
        ),
        _gap,
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: MapWithTurn(night: night)),
              _gap,
              const MiniMusicCard(),
            ],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Parked: big friendly tiles for when the car is stopped.
// ===========================================================================

class ParkedBody extends StatelessWidget {
  const ParkedBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(flex: 3, child: _BigWeather()),
        _gap,
        const Expanded(flex: 4, child: BigMusicCard()),
        _gap,
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _CarCard(night: night)),
              _gap,
              const Expanded(child: _AppGrid(columns: 4)),
            ],
          ),
        ),
      ],
    );
  }
}

class _BigWeather extends StatelessWidget {
  const _BigWeather();

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final (icon, label) = w.condition;
        return DashCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const CardLabel('Weather'),
              Icon(icon, color: accent, size: 54),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  w.temp == null ? '--°' : '${w.temp!.round()}°',
                  style: t.displayLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
              Text(
                label,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (w.high != null)
                Text(
                  'High ${w.high!.round()}°  ·  Low ${w.low!.round()}°',
                  style: t.bodyMedium?.copyWith(color: muted),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// Side rail: the apps stand in a rail on the right, close to the driver.
// ===========================================================================

class SideRailBody extends StatelessWidget {
  const SideRailBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: SpeedTile(bar: true)),
              _gap,
              Expanded(child: BigMusicCard()),
            ],
          ),
        ),
        _gap,
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _NavPanel(),
              _gap,
              Expanded(child: _CarCard(night: night)),
            ],
          ),
        ),
        _gap,
        const SizedBox(width: 92, child: VerticalDock()),
      ],
    );
  }
}

// ===========================================================================
// Ribbon: the car big on top, a strip of live cards along the bottom.
// ===========================================================================

class RibbonBody extends StatelessWidget {
  const RibbonBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: HomeCar(night: night, alignment: Alignment.center),
        ),
        const SizedBox(height: 10),
        const SizedBox(
          height: 112,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 2, child: SpeedTile()),
              _gap,
              Expanded(flex: 2, child: TurnTile()),
              _gap,
              Expanded(flex: 4, child: MiniMusicCard()),
              _gap,
              Expanded(flex: 2, child: WeatherTile()),
              _gap,
              Expanded(flex: 2, child: _TripTile()),
            ],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Apps home: big app buttons with speed and music beside them.
// ===========================================================================

class AppsHomeBody extends StatelessWidget {
  const AppsHomeBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: SpeedTile(bar: true)),
              _gap,
              Expanded(child: BigMusicCard()),
            ],
          ),
        ),
        _gap,
        Expanded(flex: 6, child: _AppGrid(columns: 4)),
      ],
    );
  }
}

/// The live map with the next turn floating on it while navigating.
class MapWithTurn extends StatelessWidget {
  const MapWithTurn({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: MapCard(night: night)),
      const Positioned(top: 10, left: 10, child: TurnOverlay()),
    ],
  );
}

/// The next-turn card, only while the navigation app is guiding.
class TurnOverlay extends StatelessWidget {
  const TurnOverlay({super.key, this.width = 380});

  final double width;

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: snap.data?.active == true
          ? SizedBox(
              key: const ValueKey('turn'),
              width: width,
              child: NextTurnCard(nav: snap.data!),
            )
          : const SizedBox(key: ValueKey('none')),
    ),
  );
}

// ===========================================================================
// Map first: the map fills the screen; turn, speed and music float on it.
// ===========================================================================

class MapFirstBody extends StatelessWidget {
  const MapFirstBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: MapCard(night: night)),
        const Positioned(top: 12, left: 12, child: TurnOverlay(width: 420)),
        const Positioned(left: 12, bottom: 12, child: _SpeedBubble()),
        // Room on the right for the map's zoom buttons.
        const Positioned(
          right: 74,
          bottom: 12,
          child: SizedBox(width: 400, height: 80, child: MiniMusicCard()),
        ),
      ],
    );
  }
}

/// Round speed badge that turns red over the limit.
class _SpeedBubble extends StatelessWidget {
  const _SpeedBubble();

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        return Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.surfaceContainerHigh.withValues(alpha: 0.94),
            border: Border.all(
              color: drive.overLimit ? alertRed : accent,
              width: 4,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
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
                style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }
}
