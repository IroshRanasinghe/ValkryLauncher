import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/app_nav.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/welcome_voice.dart';
import '../widgets/car_view.dart';
import '../widgets/photo_wheels.dart';
import '../widgets/dash_card.dart';
import 'splash_gauge.dart';
import 'splash_headlights.dart';

/// Welcome screen shown when the car starts, in the chosen [SplashStyle].
/// Tap anywhere to skip.
class StartSplash extends StatefulWidget {
  const StartSplash({super.key, this.seconds, this.ready});

  /// Overrides the setting (used by the preview button and tests).
  final int? seconds;

  /// The screen stays dark and its time doesn't run until then.
  final Future<void>? ready;

  static Future<void>? _closed;
  static DateTime? _shownAt;

  @visibleForTesting
  static void forget() => _shownAt = null;

  /// Done when the welcome screen closes; null when it isn't showing.
  static Future<void>? get closed => _closed;

  /// Shows the splash over everything (does nothing if already showing, or
  /// shown a moment ago: opening the launcher and the car start that opened
  /// it come one after the other).
  static Future<void> show({bool force = false}) async {
    if (_closed != null) return;
    final last = _shownAt;
    if (!force &&
        (!AppSettings.instance.startSplash ||
            (last != null &&
                DateTime.now().difference(last) <
                    const Duration(minutes: 1)))) {
      return;
    }
    _shownAt = DateTime.now();
    final done = Completer<void>();
    _closed = done.future;
    try {
      await _push();
    } finally {
      _closed = null;
      done.complete();
    }
  }

  static Future<void> _push() async {
    // Right after boot the app may still be building its first frame.
    var nav = appNavigator.currentState;
    for (var i = 0; nav == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      nav = appNavigator.currentState;
    }
    if (nav == null) return;
    final ready = _visible();
    await nav.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 200),
        reverseTransitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, _, _) => StartSplash(ready: ready),
        transitionsBuilder: (_, a, _, c) =>
            FadeTransition(opacity: a, child: c),
      ),
    );
  }

  /// Waits until the driver can see the launcher: after a start, the unit's
  /// boot logo or another app may be in front. Not forever, as some units
  /// may never tell.
  static Future<void> _visible() async {
    for (var i = 0; i < 75; i++) {
      final state = WidgetsBinding.instance.lifecycleState;
      final front =
          state == null ||
          state == AppLifecycleState.resumed ||
          state == AppLifecycleState.inactive;
      try {
        if (front && await NativeBridge.screenReady()) return;
      } catch (_) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  @override
  State<StartSplash> createState() => _StartSplashState();
}

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 12) return 'Good morning';
  if (h >= 12 && h < 17) return 'Good afternoon';
  if (h >= 17 && h < 22) return 'Good evening';
  return 'Good night';
}

class _StartSplashState extends State<StartSplash>
    with SingleTickerProviderStateMixin {
  late final int _secs = widget.seconds ?? AppSettings.instance.splashSeconds;
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_secs * 1000).clamp(2500, 10000)),
    // Many head units turn Android's animations off, and Flutter then runs
    // animations 20 times faster: the welcome would be over in a blink and
    // stay on its last picture. It is the whole point of the screen.
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _close;

  @override
  void initState() {
    super.initState();
    final ready = widget.ready;
    ready == null ? _begin() : ready.then((_) => _begin());
  }

  void _begin() {
    if (!mounted) return;
    // The chime as the screen comes up; the spoken welcome follows later.
    unawaited(WelcomeVoice.chime());
    _a.forward();
    _close = Timer(Duration(seconds: _secs), _done);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CarView.precacheWheels(context);
  }

  void _done() {
    if (!mounted) return;
    final nav = Navigator.of(context), route = ModalRoute.of(context);
    if (route == null || route.isFirst || !route.isActive) return;
    // The reverse camera may have opened over it: that one stays.
    route.isCurrent ? nav.pop() : nav.removeRoute(route);
  }

  @override
  void dispose() {
    _close?.cancel();
    _a.dispose();
    super.dispose();
  }

  // Parts of the animation as fractions of the whole.
  Animation<double> _part(
    double from,
    double to, [
    Curve curve = Curves.easeOutCubic,
  ]) => CurvedAnimation(
    parent: _a,
    curve: Interval(from, to, curve: curve),
  );

  static const _night = Color(0xFF05070B);

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: _done,
    child: Scaffold(
      backgroundColor: _night,
      body: switch (AppSettings.instance.splashStyle) {
        SplashStyle.headlights => SplashHeadlights(animation: _a),
        SplashStyle.ignition => SplashGauge(animation: _a),
        SplashStyle.showroom => _showroom(),
      },
    ),
  );

  /// The car rolls in to the middle of a dark, glossy floor, its lights come
  /// on, and the model name lights up behind it, then a greeting.
  Widget _showroom() {
    final s = AppSettings.instance;
    final drive = _part(0.0, 0.45);
    final nod = _part(0.25, 0.55, Curves.linear);
    final lights = _part(0.4, 0.52, Curves.easeIn);
    final brand = _part(0.42, 0.65);
    final hello = _part(0.6, 0.8);
    final greeting = greetingFor(DateTime.now());
    final details = [
      s.carYear,
      s.engineSize,
      s.carPlate,
    ].where((p) => p.isNotEmpty).join('   ·   ');
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final hasCar = s.hasCarPicture;
        // Only the built-in car is known to face right, with its
        // headlight in a fixed place.
        final builtIn = s.carImagePath == null && s.carPhoto != null;
        final k = (math.min(w / 1000, h / 480)).clamp(0.7, 1.7);
        final floor = h * 0.76;
        final carW = math.min(math.min(w * 0.64, h * 0.43 * 2.53), 1200.0);
        final carH = carW / 2.53;
        final carLeft = (w - carW) / 2;
        final travel = carLeft + carW; // from just off the left edge
        // Tyre radius as a share of the picture: 90 px of the built-in 1200.
        final ownWheel = s.carImagePath == null ? null : s.carWheels?.left;
        final tyre = ownWheel == null
            ? 90 / 1200
            : ownWheel.radius * MovingPhoto.tyre;
        final wordTop = hasCar ? h * 0.13 : h * 0.24;
        final wordBottom = hasCar ? floor - carH * 0.84 : h * 0.62;
        return AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final dx = -travel * (1 - drive.value);
            final car = CarView(
              color: s.carColor,
              night: true,
              motion: drive.value < 1 || nod.value < 1
                  ? CarMotion(
                      wheelAngle: dx / (carW * tyre),
                      // The nose dips as it brakes.
                      pitch: 0.012 * math.sin(math.pi * nod.value),
                    )
                  : CarMotion.still,
            );
            Widget rise(double v, Widget child) => Opacity(
              opacity: v,
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - v)),
                child: child,
              ),
            );
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                // The wall behind the car, lit from the floor.
                Positioned.fill(
                  bottom: h - floor,
                  child: Opacity(
                    opacity: lights.value,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment.bottomCenter,
                          radius: 1.1,
                          colors: [
                            accent.withValues(alpha: 0.34),
                            accent.withValues(alpha: 0.08),
                            Colors.transparent,
                          ],
                          stops: const [0, 0.5, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                if (s.carBrand.isNotEmpty)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: h * 0.06,
                    child: rise(
                      brand.value,
                      Text(
                        s.carBrand.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: accent,
                          fontSize: 20 * k,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 12 * k,
                        ),
                      ),
                    ),
                  ),
                // The model name, as big as fits, partly behind the car.
                Positioned(
                  left: w * 0.06,
                  right: w * 0.06,
                  top: wordTop,
                  height: wordBottom - wordTop,
                  child: Opacity(
                    opacity: brand.value,
                    child: Transform.scale(
                      scale: 1.08 - 0.08 * brand.value,
                      child: ShaderMask(
                        shaderCallback: (r) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0x66FFFFFF)],
                        ).createShader(r),
                        child: FittedBox(
                          child: Text(
                            (s.carModelName.isEmpty ? 'My car' : s.carModelName)
                                .toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 200,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 8,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (hasCar) ...[
                  // Its reflection, fading into the floor.
                  Positioned(
                    left: carLeft + dx,
                    top: floor,
                    width: carW,
                    height: carH,
                    child: Transform.flip(
                      flipY: true,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: car,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: floor,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [_night.withValues(alpha: 0.7), _night],
                          stops: const [0, 0.55],
                        ),
                      ),
                    ),
                  ),
                ],
                // The edge of the floor, drawn out from the middle.
                Positioned(
                  left: w * 0.5 * (1 - lights.value),
                  right: w * 0.5 * (1 - lights.value),
                  top: floor - 1,
                  height: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          accent,
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                if (hasCar)
                  Positioned(
                    left: carLeft + dx,
                    top: floor - carH,
                    width: carW,
                    height: carH,
                    child: Align(alignment: Alignment.bottomCenter, child: car),
                  ),
                if (builtIn)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BeamPainter(
                        lamp: Offset(
                          carLeft + dx + carW * 0.93,
                          floor - carH * 0.5,
                        ),
                        floor: floor,
                        strength: lights.value,
                      ),
                    ),
                  ),
                Positioned(
                  left: 48 * k,
                  right: 48 * k,
                  bottom: h * 0.06,
                  child: rise(
                    hello.value,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.userName.isEmpty
                                    ? '$greeting!'
                                    : '$greeting, ${s.userName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 26 * k,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Drive safe.',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 18 * k,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (details.isNotEmpty) ...[
                          const SizedBox(width: 24),
                          Flexible(
                            child: Text(
                              details,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 18 * k,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Headlight glow and the beam it throws ahead of the car, down to the floor.
class _BeamPainter extends CustomPainter {
  const _BeamPainter({
    required this.lamp,
    required this.floor,
    required this.strength,
  });

  final Offset lamp;
  final double floor;

  /// 0 is off, 1 fully on.
  final double strength;

  static const _light = Color(0xFFFFF1D6);

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final reach = size.width - lamp.dx;
    final beam = Path()
      ..moveTo(lamp.dx, lamp.dy - 3)
      ..lineTo(size.width + 60, lamp.dy - reach * 0.06)
      ..lineTo(size.width + 60, floor)
      ..lineTo(lamp.dx + reach * 0.6, floor)
      ..lineTo(lamp.dx, lamp.dy + 3)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
        ..shader = LinearGradient(
          colors: [
            _light.withValues(alpha: 0.38 * strength),
            _light.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTRB(lamp.dx, 0, size.width, floor)),
    );
    final r = reach * 0.22;
    canvas.drawCircle(
      lamp,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.9 * strength),
            _light.withValues(alpha: 0.25 * strength),
            _light.withValues(alpha: 0),
          ],
          stops: const [0, 0.2, 1],
        ).createShader(Rect.fromCircle(center: lamp, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_BeamPainter old) =>
      old.lamp != lamp || old.floor != floor || old.strength != strength;
}
