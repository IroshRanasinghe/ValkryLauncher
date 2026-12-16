import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_nav.dart';
import '../services/settings.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';

/// Welcome screen shown when the car starts: the car drives in, lights
/// come on, then the brand, model and a greeting. Tap anywhere to skip.
class StartSplash extends StatefulWidget {
  const StartSplash({super.key, this.seconds});

  /// Overrides the setting (used by the preview button and tests).
  final int? seconds;

  static bool _showing = false;

  /// Shows the splash over everything (does nothing if already showing).
  static Future<void> show({bool force = false}) async {
    if (_showing) return;
    if (!force && !AppSettings.instance.startSplash) return;
    // Right after boot the app may still be building its first frame.
    var nav = appNavigator.currentState;
    for (var i = 0; nav == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      nav = appNavigator.currentState;
    }
    if (nav == null) return;
    _showing = true;
    await nav.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 200),
        reverseTransitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, _, _) => const StartSplash(),
        transitionsBuilder: (_, a, _, c) =>
            FadeTransition(opacity: a, child: c),
      ),
    );
    _showing = false;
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
  )..forward();
  Timer? _close;

  @override
  void initState() {
    super.initState();
    _close = Timer(Duration(seconds: _secs), _done);
  }

  void _done() {
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    final drive = _part(0.0, 0.45);
    final lights = _part(0.35, 0.55, Curves.easeIn);
    final brand = _part(0.45, 0.65);
    final hello = _part(0.6, 0.8);
    final name = s.userName;
    final details = [
      s.carYear,
      s.engineSize,
      s.carPlate,
    ].where((p) => p.isNotEmpty).join('   ·   ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _done,
      child: Scaffold(
        backgroundColor: const Color(0xFF05070B),
        body: AnimatedBuilder(
          animation: _a,
          builder: (context, _) => Stack(
            children: [
              // Soft accent glow on the floor.
              Positioned.fill(
                child: Opacity(
                  opacity: lights.value,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, 0.55),
                        radius: 0.9,
                        colors: [
                          accent.withValues(alpha: 0.28),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  // Brand, model and greeting.
                  Expanded(
                    flex: 5,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 64),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Opacity(
                            opacity: brand.value,
                            child: Transform.translate(
                              offset: Offset(0, 24 * (1 - brand.value)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (s.carBrand.isNotEmpty)
                                    Text(
                                      s.carBrand.toUpperCase(),
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 10,
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    child: Text(
                                      s.carModelName.isEmpty
                                          ? 'My car'
                                          : s.carModelName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 96,
                                        fontWeight: FontWeight.w800,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                  if (details.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      details,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 22,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 36),
                          Opacity(
                            opacity: hello.value,
                            child: Transform.translate(
                              offset: Offset(0, 16 * (1 - hello.value)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name.isEmpty
                                        ? '${greetingFor(DateTime.now())}!'
                                        : '${greetingFor(DateTime.now())}, $name',
                                    style: t.headlineMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Drive safe.',
                                    style: t.titleLarge?.copyWith(
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // The car drives forward into place (it faces right).
                  if (s.hasCarPicture)
                    Expanded(
                      flex: 6,
                      child: Transform.translate(
                        offset: Offset(-360 * (1 - drive.value), 0),
                        child: Opacity(
                          opacity: drive.value.clamp(0, 1),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 40),
                            child: Center(
                              child: CarView(
                                color: s.carColor,
                                night: lights.value > 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              // Progress line at the bottom.
              Positioned(
                left: 64,
                right: 64,
                bottom: 40,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: _a.value,
                    minHeight: 3,
                    color: accent,
                    backgroundColor: Colors.white10,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
