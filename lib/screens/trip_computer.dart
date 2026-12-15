import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/car_link.dart';
import '../services/drive_tracker.dart';
import '../services/extra_bridge.dart';
import '../services/trip_log.dart';
import '../widgets/dash_card.dart';

/// Trip computer: compass, altitude, G-force meter and trip statistics.
/// Opened by tapping the speed card.
class TripComputerScreen extends StatefulWidget {
  const TripComputerScreen({super.key});

  @override
  State<TripComputerScreen> createState() => _TripComputerScreenState();
}

class _TripComputerScreenState extends State<TripComputerScreen> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  double? _azimuth;
  Offset _g = Offset.zero; // x sideways, y forward (in g)
  double _peakG = 0;
  bool _sensorG = false;

  @override
  void initState() {
    super.initState();
    _sub = Extra.sensors().listen((e) {
      if (!mounted) return;
      setState(() {
        if (e['azimuth'] is num) _azimuth = (e['azimuth'] as num).toDouble();
        if (e['gx'] is num && e['gy'] is num) {
          _sensorG = true;
          final g = Offset(
            (e['gx'] as num).toDouble(),
            (e['gy'] as num).toDouble(),
          );
          _g = Offset.lerp(_g, g, 0.3)!;
          _peakG = max(_peakG, _g.distance);
        }
      });
    });
    DriveTracker.instance.addListener(_gpsG);
  }

  /// Without an accelerometer, estimate forward G from GPS speed changes.
  void _gpsG() {
    if (_sensorG || !mounted) return;
    setState(() {
      _g = Offset(0, -DriveTracker.instance.accelKmhS / 35.3);
      _peakG = max(_peakG, _g.distance);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    DriveTracker.instance.removeListener(_gpsG);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = DriveTracker.instance;
    // GPS heading while moving is reliable; the compass sensor when parked.
    final heading = d.speedKmh > 5 && d.headingDeg != null
        ? d.headingDeg
        : (_azimuth ?? d.headingDeg);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Trip computer',
                    style: t.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Reset trip'),
                    onPressed: () {
                      d.resetTrip();
                      CarLink.instance.resetTrip();
                      setState(() => _peakG = 0);
                    },
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListenableBuilder(
                  listenable: Listenable.merge([d, CarLink.instance]),
                  builder: (context, _) => Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: DashCard(
                          child: Column(
                            children: [
                              const CardLabel('Compass'),
                              Expanded(
                                child: CustomPaint(
                                  painter: _CompassPainter(
                                    heading: heading,
                                    accent: accent,
                                  ),
                                  child: Center(
                                    child: Text(
                                      heading == null
                                          ? '—'
                                          : '${heading.round()}°  ${_dir(heading)}',
                                      style: t.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                'Altitude  ${d.altitude == null ? '—' : '${d.altitude!.round()} m'}',
                                style: t.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: DashCard(
                          child: Column(
                            children: [
                              const CardLabel('G-force'),
                              Expanded(
                                child: CustomPaint(
                                  painter: _GPainter(g: _g, accent: accent),
                                  size: Size.infinite,
                                ),
                              ),
                              Text(
                                'Now ${_g.distance.toStringAsFixed(2)} g   ·   Peak ${_peakG.toStringAsFixed(2)} g',
                                style: t.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: DashCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _stat(
                                t,
                                'Trip',
                                '${d.tripKm.toStringAsFixed(1)} km',
                              ),
                              _stat(t, 'Drive time', _time(d.driveTime)),
                              _stat(
                                t,
                                'Average speed',
                                '${d.avgSpeedKmh.round()} km/h',
                              ),
                              _stat(
                                t,
                                'Top speed',
                                '${d.maxSpeedKmh.round()} km/h',
                              ),
                              if (TripLog.instance.current case final c?)
                                _stat(
                                  t,
                                  'Drive score so far',
                                  '${driveScore(c)}',
                                ),
                              if (CarLink.instance.tripKmL != null)
                                _stat(
                                  t,
                                  'Fuel economy',
                                  '${CarLink.instance.tripKmL!.toStringAsFixed(1)} km/L',
                                ),
                            ],
                          ),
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
    );
  }

  Widget _stat(TextTheme t, String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: t.bodyLarge),
      Text(
        value,
        style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
    ],
  );

  static String _time(Duration d) => d.inMinutes >= 60
      ? '${d.inHours}h ${d.inMinutes % 60}m'
      : '${d.inMinutes} min';

  static String _dir(double h) => const [
    'N',
    'NE',
    'E',
    'SE',
    'S',
    'SW',
    'W',
    'NW',
  ][((h + 22.5) % 360 ~/ 45)];
}

class _CompassPainter extends CustomPainter {
  _CompassPainter({required this.heading, required this.accent});

  final double? heading;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = min(size.width, size.height) / 2 - 8;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.grey.withValues(alpha: 0.5);
    canvas.drawCircle(c, r, ring);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    // Rotate the dial so the car's heading points up.
    canvas.rotate(-(heading ?? 0) * pi / 180);
    for (var deg = 0; deg < 360; deg += 15) {
      final a = deg * pi / 180;
      final major = deg % 90 == 0;
      final p1 = Offset(sin(a), -cos(a)) * (r - (major ? 16 : 8));
      final p2 = Offset(sin(a), -cos(a)) * r;
      canvas.drawLine(p1, p2, ring..strokeWidth = major ? 3 : 1.5);
      if (major) {
        final tp = TextPainter(
          text: TextSpan(
            text: const ['N', 'E', 'S', 'W'][deg ~/ 90],
            style: TextStyle(
              color: deg == 0 ? accent : Colors.grey,
              fontFamily: 'Roboto',
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final pos = Offset(sin(a), -cos(a)) * (r - 32);
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate((heading ?? 0) * pi / 180); // keep letters upright
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
    canvas.restore();
    // Fixed pointer at the top = direction of travel.
    final tri = Path()
      ..moveTo(c.dx, c.dy - r - 2)
      ..lineTo(c.dx - 10, c.dy - r + 16)
      ..lineTo(c.dx + 10, c.dy - r + 16)
      ..close();
    canvas.drawPath(tri, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_CompassPainter old) =>
      old.heading != heading || old.accent != accent;
}

class _GPainter extends CustomPainter {
  _GPainter({required this.g, required this.accent});

  final Offset g;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = min(size.width, size.height) / 2 - 8;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.grey.withValues(alpha: 0.45);
    for (final f in [0.33, 0.66, 1.0]) {
      canvas.drawCircle(c, r * f, line..strokeWidth = f == 1 ? 2 : 1);
    }
    canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), line);
    canvas.drawLine(c - Offset(0, r), c + Offset(0, r), line);
    // 1 g at the outer ring; braking moves the dot up, accelerating down.
    final p = c + Offset(g.dx.clamp(-1, 1) * r, g.dy.clamp(-1, 1) * r);
    canvas.drawCircle(p, 14, Paint()..color = accent);
    canvas.drawCircle(
      p,
      14,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_GPainter old) => old.g != g || old.accent != accent;
}
