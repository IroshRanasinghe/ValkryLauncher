import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'start_splash.dart' show greetingFor;

/// The "Ignition" welcome screen: a rev counter sweeps to the red line and
/// back, as in a car being started, and settles at idle while the car comes
/// out of the dark in front of it.
class SplashGauge extends StatelessWidget {
  const SplashGauge({super.key, required this.animation});

  /// Runs once from 0 to 1 over the whole welcome screen.
  final Animation<double> animation;

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  /// Engine speed (thousands) at [t]: up to the red line, back to idle.
  static double revsAt(double t) {
    const top = 8.0, idle = 0.9;
    if (t < 0.3) return top * _part(t, 0.08, 0.3, Curves.easeInOutCubic);
    return top - (top - idle) * _part(t, 0.32, 0.55, Curves.easeInOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final greeting = greetingFor(DateTime.now());
    final details = [
      s.carYear,
      s.engineSize,
      s.carPlate,
    ].where((p) => p.isNotEmpty).join('   ·   ');
    return ColoredBox(
      color: const Color(0xFF040507),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final r = math.min(w * 0.4, h * 0.42);
          final c = Offset(w / 2, h * 0.47);
          final k = r / 200;
          final hasCar = s.hasCarPicture;
          final carW = math.min(math.min(r * 2.35, w * 0.92), 1200.0);
          final carH = carW / 2.53;
          final model = s.carModelName.isEmpty ? 'My car' : s.carModelName;
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final t = animation.value;
              final revs = revsAt(t);
              final lit = _part(t, 0.36, 0.6, Curves.easeInOut);
              final words = _part(t, 0.52, 0.72, Curves.easeOutCubic);
              Widget rise(Widget child) => Opacity(
                opacity: words,
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - words)),
                  child: child,
                ),
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RevPainter(
                        centre: c,
                        radius: r,
                        revs: revs,
                        shown: _part(t, 0, 0.1, Curves.easeOut),
                        accent: accent,
                        glow: math.max(revs / 8, lit * 0.55),
                      ),
                    ),
                  ),
                  // Greeting, inside the top of the dial.
                  Positioned(
                    left: c.dx - r * 0.48,
                    width: r * 0.96,
                    top: c.dy - r * 0.7,
                    height: r * 0.27,
                    child: rise(
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(
                              greeting,
                              style: TextStyle(
                                color: s.userName.isEmpty
                                    ? Colors.white
                                    : Colors.white70,
                                fontSize: (s.userName.isEmpty ? 22 : 16) * k,
                              ),
                            ),
                            if (s.userName.isNotEmpty)
                              Text(
                                s.userName,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 26 * k,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasCar)
                    Positioned(
                      left: c.dx - carW / 2,
                      top: c.dy + r * 0.52 - carH,
                      width: carW,
                      height: carH,
                      child: Opacity(
                        opacity: _part(t, 0.05, 0.2, Curves.easeOut),
                        child: Transform.scale(
                          scale: 0.94 + 0.06 * lit,
                          alignment: Alignment.bottomCenter,
                          // A black shape against the dial until it is lit.
                          child: ColorFiltered(
                            colorFilter: ColorFilter.mode(
                              Color.lerp(Colors.black, Colors.white, lit)!,
                              BlendMode.modulate,
                            ),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: CarView(color: s.carColor, night: true),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Brand, model and details, in the gap under the dial. With
                  // no car picture they take its place.
                  Positioned(
                    left: hasCar ? w * 0.06 : c.dx - r * 0.66,
                    right: hasCar ? w * 0.06 : w - c.dx - r * 0.66,
                    top: hasCar ? c.dy + r * 0.6 : c.dy - r * 0.35,
                    bottom: hasCar ? h * 0.04 : h - c.dy - r * 0.5,
                    child: rise(
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            if (s.carBrand.isNotEmpty)
                              Text(
                                s.carBrand.toUpperCase(),
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 15 * k,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 7 * k,
                                ),
                              ),
                            Text(
                              model,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 52 * k,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Text(
                                details,
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 16 * k,
                                  letterSpacing: 1.5,
                                ),
                              ),
                          ],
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

/// The dial: 0 to 8, red from 7, open at the bottom.
class _RevPainter extends CustomPainter {
  const _RevPainter({
    required this.centre,
    required this.radius,
    required this.revs,
    required this.shown,
    required this.accent,
    required this.glow,
  });

  final Offset centre;
  final double radius;
  final double revs;

  /// How much of the dial has appeared, 0 to 1.
  final double shown;
  final Color accent;
  final double glow;

  static const _max = 8, _redFrom = 7;
  static const _red = Color(0xFFFF3B30);
  static const _start = math.pi * 5 / 6, _sweep = math.pi * 4 / 3;

  double _angle(double revs) => _start + _sweep * revs / _max;

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius;
    Offset at(double angle, double d) =>
        centre + Offset(math.cos(angle), math.sin(angle)) * d;

    // Light behind the car.
    final halo = Rect.fromCircle(center: centre, radius: r * 1.25);
    canvas.drawRect(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: 0.5 * glow),
            accent.withValues(alpha: 0.14 * glow),
            accent.withValues(alpha: 0),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(halo),
    );

    // Rim, and the part the needle has passed.
    final rim = Rect.fromCircle(center: centre, radius: r);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.012
      ..color = Colors.white.withValues(alpha: 0.22 * shown);
    canvas.drawArc(rim, _start, _sweep * shown, false, line);
    final passed = _sweep * revs / _max;
    if (passed > 0) {
      canvas.drawArc(
        rim,
        _start,
        passed,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.07
          ..color = accent.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.035),
      );
      canvas.drawArc(
        rim,
        _start,
        passed,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.025
          ..color = accent,
      );
    }

    // Marks and numbers.
    for (var i = 0; i <= _max * 5; i++) {
      final v = i / 5;
      if (v / _max > shown) break;
      final major = i % 5 == 0;
      final red = v >= _redFrom;
      final a = _angle(v);
      canvas.drawLine(
        at(a, r * 0.965),
        at(a, r * (major ? 0.87 : 0.92)),
        Paint()
          ..strokeWidth = r * (major ? 0.016 : 0.007)
          ..color = red
              ? _red
              : Colors.white.withValues(alpha: v <= revs ? 1 : 0.45),
      );
      if (!major) continue;
      final number = TextPainter(
        text: TextSpan(
          text: '${i ~/ 5}',
          style: TextStyle(
            fontFamily: 'Roboto',
            color: red
                ? _red
                : Colors.white.withValues(alpha: v <= revs ? 1 : 0.55),
            fontSize: r * 0.095,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      number.paint(
        canvas,
        at(a, r * 0.79) - Offset(number.width / 2, number.height / 2),
      );
      number.dispose();
    }

    // Needle: only its outer part, so it clears the car and the greeting.
    final a = _angle(revs);
    for (final (width, color, blur) in [
      (0.05, accent.withValues(alpha: 0.6), 0.025),
      (0.02, Colors.white, 0.0),
    ]) {
      canvas.drawLine(
        at(a, r * 0.72),
        at(a, r * 1.03),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * width
          ..color = color.withValues(alpha: color.a * shown)
          ..maskFilter = blur == 0
              ? null
              : MaskFilter.blur(BlurStyle.normal, r * blur),
      );
    }
  }

  @override
  bool shouldRepaint(_RevPainter old) =>
      old.revs != revs ||
      old.shown != shown ||
      old.glow != glow ||
      old.centre != centre ||
      old.radius != radius ||
      old.accent != accent;
}
