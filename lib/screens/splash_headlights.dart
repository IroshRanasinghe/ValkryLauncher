import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'start_splash.dart' show greetingFor;

/// The "Headlights" welcome screen: in the dark the headlights flicker on
/// and light up the car, then comes the greeting.
///
/// The car is seen from the front where its paint has such a picture, and
/// from the side otherwise.
class SplashHeadlights extends StatelessWidget {
  const SplashHeadlights({super.key, required this.animation});

  /// Runs once from 0 to 1 over the whole welcome screen.
  final Animation<double> animation;

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  /// How bright the headlights are at [t]: one flicker, then on.
  static double lampsAt(double t) {
    if (t < 0.10) return 0;
    if (t < 0.13) return 0.8;
    if (t < 0.16) return 0.08;
    return 0.3 + 0.7 * _part(t, 0.16, 0.24, Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final paint = s.carImagePath == null ? aquaPaint(s.carPhoto) : null;
    final front = paint?.hasEnds ?? false;
    final greeting = greetingFor(DateTime.now());
    final details = [
      s.carYear,
      s.engineSize,
      s.carPlate,
    ].where((p) => p.isNotEmpty).join('   ·   ');
    return ColoredBox(
      color: const Color(0xFF040506),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final tall = w < h * 1.2;
          final k = math.min(w / (tall ? 600 : 1024), h / 600).clamp(0.7, 1.8);
          // The picture. From the front, the car fills only its middle.
          final double picW, carX;
          if (front) {
            picW = math.min(h * (tall ? 0.5 : 0.78) * 2.53, w * 1.7);
            carX = tall ? w / 2 : w * 0.675;
          } else {
            picW = math.min(w * (tall ? 0.9 : 0.6), h * 0.62 * 2.53);
            carX = tall ? w / 2 : w * 0.97 - picW / 2;
          }
          final picH = picW / 2.53;
          final pic = Rect.fromLTWH(
            carX - picW / 2,
            tall ? h * 0.9 - picH : (h - picH) / 2,
            picW,
            picH,
          );
          Offset at(double x, double y) =>
              pic.topLeft + Offset(picW * x, picH * y);
          final lamps = front
              ? [at(0.3275, 0.513), at(0.671, 0.513)]
              : paint != null
              ? [at(0.93, 0.5)]
              : const <Offset>[];
          final margin = 48 * k;
          final carLeft = front ? carX - picW * 0.24 : pic.left;
          final words = !s.hasCarPicture
              ? Rect.fromLTRB(margin, h * 0.2, w - margin, h * 0.8)
              : tall
              ? Rect.fromLTRB(margin, h * 0.06, w - margin, pic.top - 8)
              : Rect.fromLTRB(margin, h * 0.12, carLeft - 20 * k, h * 0.88);
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final t = animation.value;
              final on = lampsAt(t);
              final seen = math.max(
                on * 0.35,
                _part(t, 0.2, 0.42, Curves.easeInOut),
              );
              final text = _part(t, 0.38, 0.55, Curves.easeOutCubic);
              return Stack(
                children: [
                  if (s.hasCarPicture) ...[
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _FloorPainter(pic: pic, strength: seen),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: pic,
                      child: Opacity(
                        opacity: seen,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              // Pictures don't grow past their own size, but
                              // the lamps must stay on them on any screen.
                              child: FittedBox(
                                child: SizedBox(
                                  width: 1200,
                                  height: 474,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: CarView(
                                      color: s.carColor,
                                      night: true,
                                      side: front
                                          ? CarSide.front
                                          : CarSide.right,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // The driver's own number on the empty plate.
                            if (front && s.carPlate.isNotEmpty)
                              Positioned(
                                left: picW * 0.4542,
                                top: picH * 0.6646,
                                width: picW * 0.0942,
                                height: picH * 0.0992,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F3EE),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(picW * 0.005),
                                    child: FittedBox(
                                      child: Text(
                                        s.carPlate,
                                        style: const TextStyle(
                                          color: Color(0xFF111111),
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _LampPainter(
                          lamps: lamps,
                          size: front ? picW * 0.19 : picW * 0.22,
                          strength: on,
                        ),
                      ),
                    ),
                  ],
                  Positioned.fromRect(
                    rect: words,
                    child: Opacity(
                      opacity: text,
                      child: Transform.translate(
                        offset: Offset(0, 16 * (1 - text)),
                        child: FittedBox(
                          fit: s.hasCarPicture
                              ? BoxFit.scaleDown
                              : BoxFit.contain,
                          alignment: s.hasCarPicture
                              ? Alignment.centerLeft
                              : Alignment.center,
                          child: Column(
                            crossAxisAlignment: s.hasCarPicture
                                ? CrossAxisAlignment.start
                                : CrossAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.userName.isEmpty
                                    ? greeting.replaceFirst(' ', '\n')
                                    : '${greeting.replaceFirst(' ', '\n')},\n'
                                          '${s.userName}',
                                textAlign: s.hasCarPicture
                                    ? TextAlign.start
                                    : TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 54 * k,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                ),
                              ),
                              SizedBox(height: 18 * k),
                              Text(
                                [
                                  s.carBrand,
                                  s.carModelName.isEmpty
                                      ? 'My car'
                                      : s.carModelName,
                                ].where((p) => p.isNotEmpty).join(' '),
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 24 * k,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (details.isNotEmpty)
                                Padding(
                                  padding: EdgeInsets.only(top: 4 * k),
                                  child: Text(
                                    details,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 18 * k,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

const _light = Color(0xFFFFF0D2);

/// The pool of light on the floor under the car.
class _FloorPainter extends CustomPainter {
  const _FloorPainter({required this.pic, required this.strength});
  final Rect pic;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(pic.center.dx, pic.bottom - pic.height * 0.02);
    canvas.scale(1, 0.15);
    final r = pic.width * 0.42;
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _light.withValues(alpha: 0.34 * strength),
            _light.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FloorPainter old) =>
      old.pic != pic || old.strength != strength;
}

/// The glare of the headlights, each with a thin streak across.
class _LampPainter extends CustomPainter {
  const _LampPainter({
    required this.lamps,
    required this.size,
    required this.strength,
  });

  final List<Offset> lamps;
  final double size;
  final double strength;

  @override
  void paint(Canvas canvas, Size _) {
    if (strength <= 0) return;
    Color c(Color base, double a) => base.withValues(alpha: a * strength);
    for (final lamp in lamps) {
      canvas.save();
      canvas.translate(lamp.dx, lamp.dy);
      final circle = Rect.fromCircle(center: Offset.zero, radius: size);
      canvas.drawCircle(
        Offset.zero,
        size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              c(Colors.white, 1),
              c(_light, 0.8),
              c(_light, 0.26),
              c(_light, 0.08),
              c(_light, 0),
            ],
            stops: const [0, 0.08, 0.28, 0.6, 1],
          ).createShader(circle),
      );
      canvas.scale(1, 0.014);
      canvas.drawCircle(
        Offset.zero,
        size * 0.85,
        Paint()
          ..shader = RadialGradient(
            colors: [c(Colors.white, 0.9), c(_light, 0)],
          ).createShader(circle),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LampPainter old) =>
      old.strength != strength || old.size != size || old.lamps != lamps;
}
