import 'dart:math';

import 'package:flutter/material.dart';

/// Light snow drifting down over the screen for the Christmas theme.
///
/// One controller and one painter for every flake, so it stays cheap on
/// head units. It never takes touches.
class Snowfall extends StatefulWidget {
  const Snowfall({super.key, this.flakes = 70, this.night = true});

  final int flakes;

  /// Night snow is white; day snow is tinted blue-grey so it shows on
  /// the light background.
  final bool night;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _Flake {
  _Flake(Random r)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      size = 1.2 + r.nextDouble() * 2.6,
      // Whole screens per 60 s loop, so the loop wraps without a jump.
      falls = 2 + r.nextInt(4),
      sway = r.nextDouble() * pi * 2,
      opacity = 0.35 + r.nextDouble() * 0.5;

  final double x, y, size, sway, opacity;
  final int falls;
}

class _SnowfallState extends State<Snowfall>
    with SingleTickerProviderStateMixin {
  // A long loop: each flake falls a whole number of screens per loop.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();
  late List<_Flake> _flakes = _make();

  List<_Flake> _make() {
    final r = Random(25); // fixed seed: same pattern every launch
    return List.generate(widget.flakes, (_) => _Flake(r));
  }

  @override
  void didUpdateWidget(Snowfall old) {
    super.didUpdateWidget(old);
    if (old.flakes != widget.flakes) _flakes = _make();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _SnowPainter(
          _c,
          _flakes,
          widget.night ? Colors.white : const Color(0xFF9FB3C8),
        ),
      ),
    ),
  );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.t, this.flakes, this.color) : super(repaint: t);

  final Animation<double> t;
  final List<_Flake> flakes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final f in flakes) {
      final y = (f.y + t.value * f.falls) % 1.0;
      // Six side-to-side drifts per loop.
      final x = f.x + sin(t.value * pi * 12 + f.sway) * 0.012;
      paint.color = color.withValues(alpha: f.opacity);
      canvas.drawCircle(
        Offset((x % 1.0) * size.width, y * size.height),
        f.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) =>
      old.flakes != flakes || old.color != color;
}
