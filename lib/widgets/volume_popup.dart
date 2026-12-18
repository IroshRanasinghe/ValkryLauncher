import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/volume.dart';
import 'dash_card.dart';

/// The launcher's own volume pop-up: a tall bar at the right edge to drag,
/// the level in percent, and mute. Goes away by itself a few seconds after
/// the last change.
class VolumePopup extends StatefulWidget {
  const VolumePopup({super.key});

  /// How long it stays after the last change.
  static const stay = Duration(seconds: 3);

  @override
  State<VolumePopup> createState() => _VolumePopupState();
}

class _VolumePopupState extends State<VolumePopup> {
  static const _barHeight = 230.0;

  Timer? _hide;

  @override
  void initState() {
    super.initState();
    VolumeControl.touched.addListener(_keep);
  }

  @override
  void dispose() {
    VolumeControl.touched.removeListener(_keep);
    _hide?.cancel();
    super.dispose();
  }

  void _keep() {
    _hide?.cancel();
    _hide = Timer(VolumePopup.stay, VolumeControl.hide);
  }

  void _setFrom(double y, double height) {
    final max = VolumeControl.level.value.$2;
    final share = (1 - y / height).clamp(0.0, 1.0);
    final v = (share * max).round();
    if (v != VolumeControl.level.value.$1) unawaited(VolumeControl.set(v));
    VolumeControl.show();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: VolumeControl.shown,
    builder: (context, shown, child) => IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: AnimatedSlide(
          offset: shown ? Offset.zero : const Offset(0.4, 0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: child,
        ),
      ),
    ),
    child: _panel(context),
  );

  Widget _panel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 12,
      borderRadius: BorderRadius.circular(32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
        child: ValueListenableBuilder<(int, int)>(
          valueListenable: VolumeControl.level,
          builder: (context, level, _) {
            final (v, max) = level;
            final share = max == 0 ? 0.0 : v / max;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${(share * 100).round()}',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _setFrom(d.localPosition.dy, _barHeight),
                  onVerticalDragUpdate: (d) =>
                      _setFrom(d.localPosition.dy, _barHeight),
                  child: SizedBox(
                    width: 64,
                    height: _barHeight,
                    child: _Bar(share: share, track: scheme.onSurface),
                  ),
                ),
                const SizedBox(height: 10),
                // No tooltip: the pop-up stands above the app's overlay.
                IconButton(
                  iconSize: 30,
                  icon: Icon(
                    v == 0
                        ? Icons.volume_off_rounded
                        : Icons.volume_mute_rounded,
                    color: v == 0 ? accent : null,
                    semanticLabel: v == 0 ? 'Unmute' : 'Mute',
                  ),
                  onPressed: () => unawaited(VolumeControl.toggleMute()),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.share, required this.track});

  final double share;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(child: ColoredBox(color: track.withValues(alpha: 0.1))),
        AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 120),
          heightFactor: share,
          widthFactor: 1,
          child: ColoredBox(color: accent),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Icon(
            share == 0
                ? Icons.volume_off_rounded
                : share < 0.5
                ? Icons.volume_down_rounded
                : Icons.volume_up_rounded,
            size: 28,
            color: share > 0.12 ? Colors.white : track.withValues(alpha: 0.7),
          ),
        ),
      ],
    ),
  );
}

/// A speaker with a ring round it that fills with the volume. Crossed out
/// when muted.
class VolumeRing extends StatelessWidget {
  const VolumeRing({super.key, this.size = 26, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Colors.white;
    return ValueListenableBuilder<(int, int)>(
      valueListenable: VolumeControl.level,
      builder: (context, level, _) {
        final (v, max) = level;
        return CustomPaint(
          size: Size.square(size),
          painter: _RingPainter(max == 0 ? 0 : v / max, c, accent),
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              v == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              size: size * 0.55,
              color: c,
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.share, this.track, this.fill);

  final double share;
  final Color track, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      paint..color = track.withValues(alpha: 0.22),
    );
    if (share > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * share,
        false,
        paint..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.share != share || old.track != track || old.fill != fill;
}
