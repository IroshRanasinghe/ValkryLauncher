import 'dart:async';

import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import 'dash_card.dart';

/// Bars that move with the music. Android only lets an app read the sound
/// with the microphone permission; until then the big one offers a button
/// and the small one is a plain icon.
class SoundBars extends StatefulWidget {
  const SoundBars({super.key}) : small = false;
  const SoundBars.small({super.key}) : small = true;

  final bool small;

  @override
  State<SoundBars> createState() => _SoundBarsState();
}

class _SoundBarsState extends State<SoundBars> {
  bool? _allowed;
  StreamSubscription<List<double>>? _sub;
  Timer? _quiet;
  final _levels = ValueNotifier<List<double>>(const []);

  @override
  void initState() {
    super.initState();
    Extra.hasSoundPermission().then(_start);
  }

  void _start(bool ok) {
    if (!mounted) return;
    setState(() => _allowed = ok);
    if (!ok) return;
    _sub ??= Extra.soundBars.listen((now) {
      _show(now);
      // The sound stops arriving when the music does: let the bars fall.
      _quiet?.cancel();
      _quiet = Timer.periodic(const Duration(milliseconds: 60), (t) {
        _show(List.filled(now.length, 0));
        if (_levels.value.every((v) => v == 0)) t.cancel();
      });
    });
  }

  /// Up at once, down slowly.
  void _show(List<double> now) {
    final old = _levels.value;
    _levels.value = [
      for (var i = 0; i < now.length; i++)
        i < old.length && old[i] - 0.06 > now[i] ? old[i] - 0.06 : now[i],
    ];
  }

  @override
  void dispose() {
    _sub?.cancel();
    _quiet?.cancel();
    _levels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.small) {
      return SizedBox.square(
        dimension: 30,
        child: _allowed == true
            ? CustomPaint(painter: _BarsPainter(_levels, 5, accent))
            : Icon(Icons.graphic_eq_rounded, color: accent, size: 30),
      );
    }
    return SizedBox(
      height: 110,
      width: double.infinity,
      child: switch (_allowed) {
        null => null,
        true => CustomPaint(painter: _BarsPainter(_levels, 24, accent)),
        false => Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: accent, size: 40),
            const SizedBox(width: 16),
            const Expanded(
              child: Text(
                'Bars that move with the music. Android asks for the '
                'microphone permission for this; only the music playing is '
                'read, and nothing is recorded.',
              ),
            ),
            const SizedBox(width: 16),
            FilledButton(
              onPressed: () async => _start(await Extra.soundPermission()),
              child: const Text('Turn on'),
            ),
          ],
        ),
      },
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.levels, this.count, this.color) : super(repaint: levels);

  final ValueNotifier<List<double>> levels;
  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final l = levels.value;
    final step = size.width / count;
    final w = step * 0.62;
    for (var i = 0; i < count; i++) {
      final v = l.isEmpty ? 0.0 : l[i * l.length ~/ count];
      final h = (v * size.height).clamp(w * 0.5, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * step + (step - w) / 2, size.height - h, w, h),
          Radius.circular(w * 0.3),
        ),
        Paint()..color = color.withValues(alpha: 0.45 + 0.55 * v),
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.color != color || old.count != count;
}
