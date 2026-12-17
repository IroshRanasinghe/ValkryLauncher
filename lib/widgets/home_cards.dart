import 'dart:async';
import 'dart:math' as math;
import 'song_art.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../screens/trip_computer.dart';
import '../services/drive_tracker.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/weather_service.dart';
import '../services/units.dart';
import 'dash_card.dart';

// ---------------------------------------------------------------------------
// Speed gauge
// ---------------------------------------------------------------------------

class SpeedCard extends StatelessWidget {
  const SpeedCard({super.key});

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([drive, AppSettings.instance]),
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final limit = DriveTracker.instance.activeLimit;
        if (drive.permissionDenied) {
          return DashCard(
            onTap: () async {
              await Geolocator.openAppSettings();
            },
            child: const Row(
              children: [
                Icon(Icons.location_off_rounded),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Allow location to show speed, trip and weather'),
                ),
              ],
            ),
          );
        }
        final over = drive.overLimit;
        final mins = drive.driveTime.inMinutes;
        final driveText = mins >= 60
            ? '${mins ~/ 60}h ${mins % 60}m'
            : '$mins min';
        return DashCard(
          padding: 14,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const TripComputerScreen()),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const CardLabel('Speed'),
                  const Spacer(),
                  if (limit > 0) LimitSign(limit: limit, active: over),
                ],
              ),
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: drive.shownKmh),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, speed, _) => CustomPaint(
                    painter: GaugePainter(
                      speed: Units.show(speed),
                      limit: Units.show(limit),
                      over: over,
                      dark: Theme.of(context).brightness == Brightness.dark,
                      arcColor: speedArcColor(drive),
                      segmented: AppSettings.instance.segmentedDial,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: FittedBox(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                Units.speedNumber(speed),
                                style: t.displayLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: over ? alertRed : null,
                                  height: 1,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text(
                                Units.speedUnit.toUpperCase(),
                                style: t.labelLarge?.copyWith(
                                  letterSpacing: 2,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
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
              Row(
                children: [
                  _Stat('Trip', Units.distance(drive.tripKm)),
                  _Stat('Drive', driveText),
                  _Stat('Heading', drive.headingLabel),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: t.labelSmall?.copyWith(
              letterSpacing: 1.2,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// 240° arc dial, 0–180 km/h or 0–120 mph, with ticks, labels and a glowing value arc.
class GaugePainter extends CustomPainter {
  GaugePainter({
    required this.speed,
    required this.limit,
    required this.over,
    required this.dark,
    this.strokeFactor = 0.07,
    this.segmented = false,
    Color? arcColor,
  }) : arcColor = arcColor ?? accent;

  /// Draw the value as lit segments instead of a smooth arc.
  final bool segmented;

  /// Colour of the value arc (see [speedArcColor]).
  final Color arcColor;

  /// Arc thickness as a share of the radius.
  final double strokeFactor;
  final double speed;
  final double limit;
  final bool over;
  final bool dark;

  final double _gaugeMax = Units.dialMax(180);

  static const _start = math.pi * 150 / 180; // 7 o'clock
  static const _sweep = math.pi * 240 / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height * 1.12) / 2 - 6;
    final c = Offset(size.width / 2, size.height / 2 + r * 0.08);
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = r * strokeFactor;
    final fg = dark ? Colors.white : Colors.black;

    // Track (the segmented style draws its own dim segments)
    if (!segmented) {
      canvas.drawArc(
        rect,
        _start,
        _sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = fg.withValues(alpha: 0.08),
      );
    }

    // Ticks + labels
    final labelStyle = TextStyle(
      fontFamily: 'Roboto', // Android's own; names it for the screenshot tests
      color: fg.withValues(alpha: 0.5),
      fontSize: math.max(9, r * 0.085),
      fontWeight: FontWeight.w600,
    );
    for (var v = 0; v <= _gaugeMax; v += 10) {
      final a = _start + _sweep * v / _gaugeMax;
      final major = v % 20 == 0;
      final dir = Offset(math.cos(a), math.sin(a));
      final outer = r - stroke * (segmented ? 1.7 : 1.1);
      final inner = outer - (major ? r * 0.09 : r * 0.05);
      canvas.drawLine(
        c + dir * inner,
        c + dir * outer,
        Paint()
          ..strokeWidth = major ? 2 : 1.2
          ..strokeCap = StrokeCap.round
          ..color = fg.withValues(alpha: major ? 0.45 : 0.22),
      );
      if (major && v % (_gaugeMax > 120 ? 40 : 20) == 0) {
        final tp = TextPainter(
          text: TextSpan(text: '$v', style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = c + dir * (inner - r * 0.11);
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Limit marker
    if (limit > 0) {
      final a = _start + _sweep * (limit.clamp(0, _gaugeMax) / _gaugeMax);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (r - stroke * 0.9),
        c + dir * (r + stroke * 0.9),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = alertRed,
      );
    }

    final frac = (speed / _gaugeMax).clamp(0.0, 1.0);
    if (segmented) {
      // 36 segments; lit ones in the speed colour, the rest dim.
      const n = 36;
      final seg = _sweep / n;
      final lit = (frac * n).ceil();
      final color = over ? alertRed : arcColor;
      final segRect = Rect.fromCircle(center: c, radius: r);
      for (var i = 0; i < n; i++) {
        canvas.drawArc(
          segRect,
          _start + seg * i + seg * 0.12,
          seg * 0.76,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 2.4
            ..strokeCap = StrokeCap.butt
            ..color = i < lit && speed > 0.5
                ? color.withValues(alpha: 0.55 + 0.45 * (i + 1) / n)
                : fg.withValues(alpha: 0.08),
        );
      }
      return;
    }

    // Value arc with glow
    if (frac > 0.002) {
      final color = over ? alertRed : arcColor;
      final sweep = _sweep * frac;
      canvas.drawArc(
        rect,
        _start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 2.2
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: dark ? 0.35 : 0.2)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 1.2),
      );
      canvas.drawArc(
        rect,
        _start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: _start,
            endAngle: _start + _sweep,
            colors: [color.withValues(alpha: 0.55), color],
            transform: const GradientRotation(0),
          ).createShader(rect),
      );
      // Tip dot
      final a = _start + sweep;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * r,
        stroke * 0.75,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(GaugePainter old) =>
      old.speed != speed ||
      old.limit != limit ||
      old.over != over ||
      old._gaugeMax != _gaugeMax ||
      old.dark != dark ||
      old.segmented != segmented ||
      old.arcColor != arcColor;
}

const steadyGreen = Color(0xFF2ECC71);

/// Dial colour: red over the limit; with "Speed colours" on, green while
/// steady, accent while speeding up and red when accelerating hard.
Color speedArcColor(DriveTracker d) {
  if (d.overLimit) return alertRed;
  if (!AppSettings.instance.speedColors || d.speedKmh < 3) return accent;
  final a = d.accelKmhS;
  if (a >= 6) return alertRed;
  if (a >= 1.5) return accent;
  return steadyGreen;
}

class LimitSign extends StatelessWidget {
  const LimitSign({super.key, required this.limit, required this.active});

  /// In km/h.
  final int limit;
  final bool active;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 300),
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: active ? alertRed.withValues(alpha: 0.2) : Colors.white,
      border: Border.all(color: alertRed, width: 4),
    ),
    child: Text(
      Units.speedNumber(limit),
      style: TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 14,
        color: active ? alertRed : Colors.black,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Now playing (wide)
// ---------------------------------------------------------------------------

class MusicCard extends StatelessWidget {
  const MusicCard({super.key, this.compact = false});

  /// Narrow, stacked version for side columns.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<NowPlaying>(
      stream: NativeBridge.nowPlaying,
      builder: (context, snap) {
        final np = snap.data ?? const NowPlaying(access: true);
        final t = Theme.of(context).textTheme;
        if (!np.access) {
          return DashCard(
            onTap: NativeBridge.openNotificationAccess,
            child: const Row(
              children: [
                Icon(Icons.music_note_rounded),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tap to allow "Car Launcher – now playing" '
                    'so music shows here',
                  ),
                ),
              ],
            ),
          );
        }
        final source = NativeBridge.findApp(np.package)?.label;
        if (compact) return _compact(context, np, source);
        return DashCard(
          padding: 12,
          child: Row(
            children: [
              GestureDetector(
                onTap: np.active ? NativeBridge.openMediaApp : _openDockMusic,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(
                    dimension: 84,
                    child:
                        songArt(np) ??
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                accent.withValues(alpha: 0.45),
                                accent.withValues(alpha: 0.12),
                              ],
                            ),
                          ),
                          child: Icon(
                            Icons.music_note_rounded,
                            size: 40,
                            color: accent,
                          ),
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardLabel(
                      np.active && source != null ? source : 'Now playing',
                    ),
                    const SizedBox(height: 2),
                    Text(
                      np.active && np.title.isNotEmpty
                          ? np.title
                          : 'Nothing playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      np.active ? np.artist : 'Tap the cover to open music',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    MediaProgress(np: np),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                iconSize: 30,
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => NativeBridge.mediaCommand('previous'),
              ),
              IconButton.filled(
                iconSize: 34,
                style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  fixedSize: const Size(56, 56),
                ),
                icon: Icon(
                  np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: () =>
                    NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
              ),
              IconButton(
                iconSize: 30,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => NativeBridge.mediaCommand('next'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _cover(NowPlaying np, double size) => GestureDetector(
    onTap: np.active ? NativeBridge.openMediaApp : _openDockMusic,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: size,
        child:
            songArt(np) ??
            ColoredBox(
              color: accent.withValues(alpha: 0.18),
              child: Icon(
                Icons.music_note_rounded,
                size: size * 0.5,
                color: accent,
              ),
            ),
      ),
    ),
  );

  Widget _compact(BuildContext context, NowPlaying np, String? source) {
    final t = Theme.of(context).textTheme;
    return DashCard(
      padding: 14,
      child: LayoutBuilder(
        builder: (context, box) {
          // Short when the next-turn card shares the column: drop the bar.
          final short = box.maxHeight < 190;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  _cover(np, short ? 48 : 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CardLabel(
                          np.active && source != null ? source : 'Music',
                        ),
                        Text(
                          np.active && np.title.isNotEmpty
                              ? np.title
                              : 'Nothing playing',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                        Text(
                          np.active ? np.artist : 'Tap the cover',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!short) MediaProgress(np: np),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    iconSize: 30,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => NativeBridge.mediaCommand('previous'),
                  ),
                  IconButton.filled(
                    iconSize: 32,
                    style: IconButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(54, 54),
                    ),
                    icon: Icon(
                      np.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    onPressed: () => NativeBridge.mediaCommand(
                      np.playing ? 'pause' : 'play',
                    ),
                  ),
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
  }

  static void _openDockMusic() {
    final pkg = AppSettings.instance.dockApp('music');
    if (pkg != null) NativeBridge.launch(pkg);
  }
}

/// Progress bar + elapsed / total time; ticks every second while playing. A
/// drag or tap on the bar jumps there, where the player allows it.
class MediaProgress extends StatefulWidget {
  const MediaProgress({
    super.key,
    required this.np,
    this.color,
    this.bar,
    this.touch = 16,
  });

  final NowPlaying np;

  /// Instead of the accent colour.
  final Color? color;

  /// The height that takes the finger: as much as the card has room for.
  final double touch;

  /// Drawn above the line and the times. It is given the
  /// part of the song that has played, 0–1, and fills the height there is.
  final Widget Function(double part)? bar;

  @override
  State<MediaProgress> createState() => _MediaProgressState();
}

class _MediaProgressState extends State<MediaProgress> {
  Timer? _timer;

  /// Where the finger is, 0–1; stays after it lets go until the player tells
  /// its new position.
  double? _at;
  bool _held = false;
  Timer? _giveUp;

  void _hold(double at) {
    _giveUp?.cancel();
    setState(() {
      _held = true;
      _at = at.clamp(0.0, 1.0);
    });
  }

  void _letGo() {
    final at = _at;
    if (!_held || at == null) return;
    _held = false;
    NativeBridge.mediaSeek(widget.np.duration * at);
    // The player may ignore it: back to where the song really is.
    _giveUp = Timer(const Duration(seconds: 2), () => setState(_clear));
  }

  void _clear() {
    _giveUp?.cancel();
    _held = false;
    _at = null;
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(MediaProgress old) {
    super.didUpdateWidget(old);
    final np = widget.np, was = old.np;
    final other = np.title != was.title || np.duration != was.duration;
    if (other || (!_held && np.receivedAt != was.receivedAt)) _clear();
    _sync();
  }

  void _sync() {
    if (widget.np.playing) {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _giveUp?.cancel();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final s = d.inSeconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = (s % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final np = widget.np;
    final total = np.duration;
    final at = _at;
    final pos = at == null ? np.currentPosition : total * at;
    // Radio streams have no length: show a LIVE badge instead of a bar.
    final bar = widget.bar;
    if (np.active && total == Duration.zero) {
      final live = Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: np.playing ? alertRed : Colors.grey.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'LIVE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      );
      if (bar == null) return live;
      return Column(
        children: [
          Expanded(child: bar(1)),
          const SizedBox(height: 6),
          live,
        ],
      );
    }
    final frac = total > Duration.zero
        ? (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final t = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final end = Text(total > Duration.zero ? _fmt(total) : '--:--', style: t);
    final line = Row(
      children: [
        Text(_fmt(pos), style: t),
        Expanded(child: _line(frac, np.canSeek && total > Duration.zero)),
        end,
      ],
    );
    if (bar == null) return line;
    return Column(
      children: [
        Expanded(child: bar(frac)),
        line,
      ],
    );
  }

  Widget _line(double frac, bool canSeek) {
    const gap = 8.0, knob = 11.0;
    final color = widget.color ?? accent;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 2 * gap;
        if (width <= 0) return const SizedBox();
        double part(Offset o) => (o.dx - gap) / width;
        final line = Padding(
          padding: const EdgeInsets.symmetric(horizontal: gap),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: frac,
              minHeight: 5,
              color: color,
              backgroundColor: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.12),
            ),
          ),
        );
        if (!canSeek) {
          return SizedBox(
            height: widget.touch,
            child: Center(child: line),
          );
        }
        return Semantics(
          slider: true,
          label: 'Place in the song',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              _hold(part(d.localPosition));
              _letGo();
            },
            onHorizontalDragStart: (d) => _hold(part(d.localPosition)),
            onHorizontalDragUpdate: (d) => _hold(part(d.localPosition)),
            onHorizontalDragEnd: (_) => _letGo(),
            onHorizontalDragCancel: () {
              if (_held) setState(_clear);
            },
            child: SizedBox(
              height: widget.touch,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  line,
                  Positioned(
                    left: gap + width * frac - knob / 2,
                    child: Container(
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Weather
// ---------------------------------------------------------------------------

class WeatherCard extends StatelessWidget {
  const WeatherCard({super.key, this.compact = false});

  /// Short version (one row) used beside the music card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        final (icon, label) = w.condition;
        if (compact) {
          return DashCard(
            padding: 14,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardLabel(w.place ?? 'Weather', maxLines: 1),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(icon, size: 40, color: accent),
                    const SizedBox(width: 10),
                    Text(
                      w.temp == null ? '--°' : '${w.temp!.round()}°',
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Text(
                  w.high == null
                      ? label
                      : '$label  ·  ${w.high!.round()}° / ${w.low!.round()}°',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          );
        }
        return DashCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const CardLabel('Weather'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(Icons.near_me_rounded, size: 14, color: muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            w.place ?? 'Here',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelMedium?.copyWith(color: muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(icon, size: 52, color: accent),
                  const SizedBox(width: 12),
                  Text(
                    w.temp == null ? '--°' : '${w.temp!.round()}°',
                    style: t.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (w.high != null)
                Text(
                  'H ${w.high!.round()}°   L ${w.low!.round()}°',
                  style: t.bodySmall?.copyWith(color: muted),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Right-hand card on Classic: the next turn while navigating, else weather.
class SideCard extends StatelessWidget {
  const SideCard({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<NavInfo>(
    stream: NativeBridge.nav,
    builder: (context, snap) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: snap.data?.active == true
          ? NextTurnCard(nav: snap.data!)
          : const WeatherCard(compact: true),
    ),
  );
}

/// Turn arrow drawn by the navigation app, on an accent tile so the
/// (usually white) arrow shows in both themes.
class TurnArrow extends StatelessWidget {
  const TurnArrow({super.key, required this.nav, this.size = 72});

  final NavInfo nav;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * 0.14),
    decoration: BoxDecoration(
      color: accent,
      borderRadius: BorderRadius.circular(size * 0.24),
    ),
    child: nav.arrow != null
        ? Image.memory(nav.arrow!, gaplessPlayback: true)
        : Icon(Icons.turn_right_rounded, color: Colors.white, size: size * 0.6),
  );
}

/// Next turn: arrow, distance, road and ETA. Tap to open the nav app.
class NextTurnCard extends StatelessWidget {
  const NextTurnCard({super.key, required this.nav, this.big = false});

  final NavInfo nav;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return DashCard(
      padding: 14,
      onTap: nav.package == null
          ? null
          : () => NativeBridge.launch(nav.package!),
      child: Row(
        children: [
          TurnArrow(nav: nav, size: big ? 96 : 68),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardLabel('Next turn'),
                Text(
                  nav.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (big ? t.displaySmall : t.headlineSmall)?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  nav.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall,
                ),
                if (nav.sub.isNotEmpty)
                  Text(
                    nav.sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
