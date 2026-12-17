import 'dart:async';
import 'dart:math' as math;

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
        true => CustomPaint(
          painter: SoundPainter(
            _levels,
            part: 1,
            bars: 24,
            color: accent,
            rest: accent,
            tallest: 110,
          ),
        ),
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

/// Bars rising from a line with the music, low notes on the left. The louder a
/// bar, the stronger its colour.
class SoundPainter extends CustomPainter {
  SoundPainter(
    this.levels, {
    required this.part,
    required this.bars,
    required this.color,
    required this.rest,
    this.tallest = 60,
  }) : super(repaint: levels);

  final ValueNotifier<List<double>> levels;
  final double part;
  final int bars;

  /// Of the part that has played, and of what is still to come.
  final Color color, rest;

  /// The bars get no higher, also where there is more room.
  final double tallest;

  /// The height of each bar without sound, 0–1: low, but not a flat line.
  static double _still(int i) => 0.08 + 0.14 * math.sin(i * 0.9).abs();

  @override
  void paint(Canvas canvas, Size size) {
    final l = levels.value;
    final step = size.width / bars;
    final width = step * 0.62;
    final most = math.min(size.height, tallest);
    final bottom = (size.height + most) / 2;
    for (var i = 0; i < bars; i++) {
      final v = l.isEmpty ? 0.0 : l[i * l.length ~/ bars].clamp(0.0, 1.0);
      final h = most * math.max(v, _still(i));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * step + (step - width) / 2, bottom - h, width, h),
          Radius.circular(math.min(width * 0.3, h / 2)),
        ),
        Paint()
          ..color = part > 0 && i / (bars - 1) <= part
              ? color.withValues(alpha: 0.45 + 0.55 * v)
              : rest,
      );
    }
  }

  @override
  bool shouldRepaint(SoundPainter old) =>
      old.levels != levels ||
      old.part != part ||
      old.bars != bars ||
      old.color != color ||
      old.rest != rest ||
      old.tallest != tallest;
}
