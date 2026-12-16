import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../services/drive_tracker.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';

/// One satellite the GPS hears.
class Satellite {
  const Satellite(this.id, this.system, this.cn0, this.used);

  final int id;

  /// Android's constellation type: 1 GPS, 2 SBAS, 3 GLONASS, 4 QZSS,
  /// 5 BeiDou, 6 Galileo, 7 NavIC.
  final int system;

  /// Signal strength in dB-Hz.
  final double cn0;
  final bool used;

  String get label =>
      '${const {1: 'G', 2: 'S', 3: 'R', 4: 'J', 5: 'C', 6: 'E', 7: 'I'}[system] ?? '?'}$id';
}

/// What the GPS hears right now: satellites, signal and the first fix.
class GpsStatusScreen extends StatefulWidget {
  const GpsStatusScreen({super.key});

  static void open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const GpsStatusScreen()),
  );

  @override
  State<GpsStatusScreen> createState() => _GpsStatusScreenState();
}

class _GpsStatusScreenState extends State<GpsStatusScreen> {
  static const _channel = EventChannel('car_launcher/gnss');
  StreamSubscription<dynamic>? _sub;
  Map<dynamic, dynamic> _data = const {};
  List<Satellite> _sats = const [];
  final _opened = DateTime.now();

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen({bool restart = false}) {
    _sub?.cancel();
    _sub = _channel
        .receiveBroadcastStream(restart ? 'restart' : null)
        .listen(
          (e) => setState(() {
            _data = e as Map<dynamic, dynamic>;
            _sats =
                [
                  for (final s in (_data['satellites'] as List? ?? const []))
                    Satellite(
                      (s['id'] as num).toInt(),
                      (s['system'] as num).toInt(),
                      (s['cn0'] as num).toDouble(),
                      s['used'] == true,
                    ),
                ]..sort((a, b) {
                  if (a.used != b.used) return a.used ? -1 : 1;
                  return b.cn0.compareTo(a.cn0);
                });
          }),
          onError: (_) {},
        );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GPS status',
                        style: t.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'The satellites your head unit\'s GPS hears right now',
                        style: t.bodyMedium?.copyWith(color: muted),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 380, child: _summary(context)),
                    const SizedBox(width: 16),
                    Expanded(child: _bars(context)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              DashCard(padding: 16, child: Text(_advice, style: t.bodyLarge)),
              const SizedBox(height: 14),
              Row(
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Restart GPS'),
                    onPressed: () {
                      setState(() => _sats = const []);
                      _listen(restart: true);
                    },
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.location_on_outlined),
                    label: const Text('Location settings'),
                    onPressed: Geolocator.openLocationSettings,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  int get _used => _sats.where((s) => s.used).length;

  /// Plain-words status, worked out from what the receiver reports.
  (String, Color) get _state {
    if (_data['supported'] == false) {
      return ('Not available on this Android version', alertRed);
    }
    if (_data['permission'] == false) return ('Location not allowed', alertRed);
    if (_data['enabled'] == false) return ('Location is off', alertRed);
    if (_used >= 4) return ('Working', const Color(0xFF34A853));
    if (_sats.isEmpty) {
      return DateTime.now().difference(_opened).inSeconds < 8
          ? ('Listening…', accent)
          : ('No satellites heard', alertRed);
    }
    return ('Searching', accent);
  }

  String get _advice {
    final (state, _) = _state;
    return switch (state) {
      'Working' =>
        'The GPS is working. It needs 4 satellites for a position; more '
            'make it steadier and quicker.',
      'Location is off' || 'Location not allowed' =>
        'Turn on location and allow it for the launcher in Location settings.',
      'No satellites heard' =>
        'The GPS hears nothing. Check the GPS aerial is plugged in at the '
            'back of the head unit and sits with a view of the sky.',
      'Searching' =>
        'The GPS hears satellites but is still working out a position. '
            'Under open sky this takes up to a minute; Restart GPS can help '
            'when it seems stuck.',
      _ => 'Waiting for the GPS to report…',
    };
  }

  Widget _summary(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (state, color) = _state;
    final pos = DriveTracker.instance.lastPosition;
    final acc = (_data['accuracy'] as num?)?.toDouble() ?? pos?.accuracy;
    final age = (_data['fixAgeMs'] as num?)?.toInt();
    final ttff = (_data['firstFixMs'] as num?)?.toInt();
    final strongest = _sats.map((s) => s.cn0).fold<double>(0, math.max);
    final top4 = ([..._sats]..sort((a, b) => b.cn0.compareTo(a.cn0)))
        .take(4)
        .map((s) => s.cn0)
        .toList();
    final avg4 = top4.isEmpty ? 0 : top4.reduce((a, b) => a + b) / top4.length;
    Widget line(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text('$a:  $b', style: t.bodyLarge),
    );
    return DashCard(
      child: ListenableBuilder(
        listenable: DriveTracker.instance,
        builder: (context, _) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _used > 0 ? '$state · $_used satellites used' : state,
                style: t.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              line('Speed', Units.speed(DriveTracker.instance.speedKmh)),
              line('Accuracy', acc == null ? '–' : '± ${acc.round()} m'),
              line(
                'Last position',
                age == null
                    ? '–'
                    : age < 3000
                    ? 'just now'
                    : '${(age / 1000).round()} s ago',
              ),
              line(
                'First position',
                ttff == null ? '–' : 'after ${(ttff / 1000).round()} s',
              ),
              line('Satellites', '$_used used, ${_sats.length} heard'),
              line(
                'Signal',
                _sats.isEmpty
                    ? '–'
                    : 'best ${strongest.round()} dB-Hz, '
                          'top 4 average ${avg4.round()} dB-Hz',
              ),
              line('GPS restarts', '${_data['restarts'] ?? 0}'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bars(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Satellite signals (dB-Hz) · lit = used for the position',
            style: t.titleSmall,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _sats.isEmpty
                ? Center(
                    child: Text(
                      'No satellites yet',
                      style: t.titleMedium?.copyWith(color: muted),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, box) {
                      // Room for about one bar per 26 px.
                      final shown = _sats
                          .take(math.max(1, box.maxWidth ~/ 26))
                          .toList();
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final s in shown)
                            Expanded(child: _Bar(s, muted: muted)),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.s, {required this.muted});

  final Satellite s;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = s.used ? accent : muted.withValues(alpha: 0.35);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text('${s.cn0.round()}', style: t.labelSmall?.copyWith(color: muted)),
          const SizedBox(height: 2),
          Flexible(
            child: FractionallySizedBox(
              heightFactor: (s.cn0 / 50).clamp(0.04, 1.0),
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: color),
                duration: const Duration(milliseconds: 300),
                builder: (_, c, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(s.label, style: t.labelSmall?.copyWith(color: muted)),
          ),
        ],
      ),
    );
  }
}
