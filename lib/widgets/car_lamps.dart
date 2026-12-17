import 'package:flutter/material.dart';

import '../services/headlights.dart';
import 'car_view.dart';

/// The lit lamps of the built-in Aqua, drawn over its photo. They fade on and
/// off with the real headlights; while those are unknown, they stay off.
class CarLamps extends StatelessWidget {
  const CarLamps({super.key, required this.side, required this.night, this.on});

  final CarSide side;
  final bool night;

  /// Shows this instead of the real headlights.
  final bool? on;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: Headlights.instance,
      builder: (_, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: on ?? Headlights.instance.on ?? false ? 1 : 0),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (_, v, _) => v == 0
            ? const SizedBox.expand()
            : CustomPaint(
                size: Size.infinite,
                painter: _LampPainter(side, v, night),
              ),
      ),
    ),
  );
}

// Measured on the 1200 × 474 photos (every paint is the same picture). The
// left side is the right side mirrored, so it needs no shapes of its own.
const _photo = Size(1200, 474);

const _sideLens = [
  Offset(1032, 207),
  Offset(1045, 205),
  Offset(1062, 207),
  Offset(1090, 216),
  Offset(1120, 234),
  Offset(1150, 252),
  Offset(1164, 269),
  Offset(1151, 269),
  Offset(1142, 275),
  Offset(1120, 273),
  Offset(1090, 267),
  Offset(1072, 258),
  Offset(1055, 240),
  Offset(1038, 222),
];
const _sideTail = [
  Offset(120, 103),
  Offset(112, 110),
  Offset(82, 163),
  Offset(66, 185),
  Offset(58, 215),
  Offset(57, 258),
  Offset(72, 247),
  Offset(76, 215),
  Offset(84, 170),
  Offset(100, 140),
];

// Car's right lamp as seen from the front / left lamp as seen from the rear;
// the other one is its mirror image around the middle of the picture.
const _frontLens = [
  Offset(384, 202),
  Offset(368, 229),
  Offset(366, 270),
  Offset(421, 278),
  Offset(474, 276),
  Offset(441, 244),
  Offset(415, 212),
];
const _rearBlock = [
  Offset(383, 205),
  Offset(381, 222),
  Offset(417, 230),
  Offset(418, 212),
];

class _LampPainter extends CustomPainter {
  _LampPainter(this.side, this.level, this.night);

  final CarSide side;

  /// 0 off, 1 fully lit.
  final double level;
  final bool night;

  static const _warm = Color(0xFFFFF1CC);
  static const _white = Color(0xFFFFFDF5);
  static const _red = Color(0xFFFF2A1F);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _photo.width, size.height / _photo.height);
    switch (side) {
      case CarSide.right || CarSide.left:
        _beam(canvas);
        _shape(canvas, _sideTail, _red, 0.75);
        _glow(canvas, const Offset(70, 205), 75, _red, 0.5);
        _shape(canvas, _sideLens, _white, 0.8);
        _glow(canvas, const Offset(1112, 246), 150, _white, 0.85);
        _bulb(canvas, const Offset(1106, 246), 17);
      case CarSide.front:
        _bothSides(canvas, () {
          _shape(canvas, _frontLens, _white, 0.6);
          _glow(canvas, const Offset(400, 246), 150, _white, 0.85);
          _bulb(canvas, const Offset(392, 244), 19);
          _bulb(canvas, const Offset(423, 251), 12);
        });
      case CarSide.rear:
        _bothSides(canvas, () {
          _shape(canvas, _rearBlock, _red, 0.75);
          _glow(canvas, const Offset(399, 190), 80, _red, 0.6);
          canvas.drawCircle(
            const Offset(399, 186),
            19,
            Paint()..color = _red.withValues(alpha: 0.75 * level),
          );
        });
    }
    canvas.restore();
  }

  void _bothSides(Canvas canvas, VoidCallback draw) {
    draw();
    canvas
      ..save()
      ..translate(_photo.width, 0)
      ..scale(-1, 1);
    draw();
    canvas.restore();
  }

  /// Light thrown ahead of the car, dipping to the road. Fainter by day.
  void _beam(Canvas canvas) {
    final path = Path()
      ..moveTo(1140, 238)
      ..lineTo(1380, 250)
      ..lineTo(1380, 470)
      ..lineTo(1140, 268)
      ..close();
    final strength = (night ? 0.55 : 0.3) * level;
    canvas.drawPath(
      path,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
        ..shader = LinearGradient(
          colors: [
            _warm.withValues(alpha: strength),
            _warm.withValues(alpha: strength * 0.35),
            _warm.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(const Rect.fromLTRB(1140, 238, 1380, 470)),
    );
  }

  void _shape(Canvas canvas, List<Offset> points, Color c, double alpha) =>
      canvas.drawPath(
        Path()..addPolygon(points, true),
        Paint()
          ..color = c.withValues(alpha: alpha * level)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );

  void _glow(Canvas canvas, Offset at, double r, Color c, double alpha) {
    final rect = Rect.fromCircle(center: at, radius: r);
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            c.withValues(alpha: alpha * level),
            c.withValues(alpha: alpha * 0.25 * level),
            c.withValues(alpha: 0),
          ],
          stops: const [0, 0.4, 1],
        ).createShader(rect),
    );
  }

  void _bulb(Canvas canvas, Offset at, double r) => canvas.drawCircle(
    at,
    r,
    Paint()
      ..color = Colors.white.withValues(alpha: level)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.35),
  );

  @override
  bool shouldRepaint(_LampPainter old) =>
      old.side != side || old.level != level || old.night != night;
}
