import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/native_bridge.dart';
import '../services/weather_service.dart';
import '../widgets/dash_card.dart';

/// Dim full-screen clock shown after a while without touches while parked.
/// The block drifts slowly so nothing burns into the screen. Tap to close.
class Screensaver extends StatefulWidget {
  const Screensaver({super.key});

  static bool showing = false;

  static Future<void> show(BuildContext context) async {
    if (showing) return;
    showing = true;
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => const Screensaver(),
        transitionsBuilder: (_, a, _, c) =>
            FadeTransition(opacity: a, child: c),
      ),
    );
    showing = false;
  }

  @override
  State<Screensaver> createState() => _ScreensaverState();
}

class _ScreensaverState extends State<Screensaver> {
  late Timer _timer;
  DateTime _now = DateTime.now();
  Alignment _pos = Alignment.center;
  final _rnd = Random();
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      setState(() {
        _now = DateTime.now();
        if (++_tick % 6 == 0) {
          // Move every 30 s.
          _pos = Alignment(
            _rnd.nextDouble() * 1.4 - 0.7,
            _rnd.nextDouble() * 1.2 - 0.6,
          );
        }
      });
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = WeatherService.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.pop(context),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: AnimatedAlign(
          duration: const Duration(seconds: 4),
          curve: Curves.easeInOut,
          alignment: _pos,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DateFormat('h:mm').format(_now),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 150,
                  fontWeight: FontWeight.w200,
                  height: 1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                [
                  DateFormat('EEEE, d MMMM').format(_now),
                  if (w.temp != null) '${w.temp!.round()}°',
                  if (w.temp != null) ?w.place,
                ].join('   ·   '),
                style: TextStyle(
                  color: accent,
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              StreamBuilder<NowPlaying>(
                stream: NativeBridge.nowPlaying,
                builder: (context, snap) {
                  final np = snap.data;
                  if (np == null || !np.active || np.title.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        np.playing
                            ? Icons.graphic_eq_rounded
                            : Icons.pause_rounded,
                        color: Colors.white54,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        np.artist.isEmpty
                            ? np.title
                            : '${np.title}  —  ${np.artist}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 20,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
