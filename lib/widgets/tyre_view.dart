import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../services/tpms.dart';
import 'dash_card.dart';

Color? tyreColor(Tpms t, Wheel w) {
  final a = t.alertsFor(w);
  if (a.contains(TyreAlert.losing)) return alertRed;
  return a.isEmpty ? null : Colors.orange;
}

/// The four pressures around a small car seen from above, for the home screen.
class TyreBlock extends StatelessWidget {
  const TyreBlock({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tpms.instance;
    final unit = AppSettings.instance.pressureUnit;
    final ink = Theme.of(context).colorScheme.onSurface;
    Widget wheel(Wheel w) {
      final r = t.reading(w);
      final old = r == null || !t.fresh(r);
      return Text(
        r == null ? '—' : unit.value(r.kpa),
        textAlign: w == Wheel.fl || w == Wheel.rl
            ? TextAlign.right
            : TextAlign.left,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: tyreColor(t, w) ?? ink.withValues(alpha: old ? 0.45 : 1),
        ),
      );
    }

    Widget side(Wheel front, Wheel rear) => SizedBox(
      width: 44,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [wheel(front), wheel(rear)],
      ),
    );

    return Semantics(
      button: true,
      label: 'Tyre pressures',
      child: Material(
        color: ink.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: ink.withValues(alpha: 0.2)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: SizedBox(
              height: 62,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  side(Wheel.fl, Wheel.rl),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(
                        width: 34,
                        height: 44,
                        child: CustomPaint(
                          painter: TyrePainter(
                            ink: ink,
                            colors: {
                              for (final w in Wheel.values) w: tyreColor(t, w),
                            },
                          ),
                        ),
                      ),
                      Text(
                        unit.label,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1,
                          color: ink.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  side(Wheel.fr, Wheel.rr),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A car body with its wheels; wheels with a problem are coloured.
class TyrePainter extends CustomPainter {
  TyrePainter({required this.ink, required this.colors});

  final Color ink;
  final Map<Wheel, Color?> colors;

  @override
  void paint(Canvas canvas, Size s) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(s.width * 0.2, 0, s.width * 0.8, s.height),
      Radius.circular(s.width * 0.22),
    );
    canvas.drawRRect(body, Paint()..color = ink.withValues(alpha: 0.12));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.04
        ..color = ink.withValues(alpha: 0.5),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          s.width * 0.3,
          s.height * 0.28,
          s.width * 0.7,
          s.height * 0.4,
        ),
        Radius.circular(s.width * 0.05),
      ),
      Paint()..color = ink.withValues(alpha: 0.3),
    );
    for (final w in Wheel.values) {
      final left = w == Wheel.fl || w == Wheel.rl;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(
              s.width * (left ? 0.14 : 0.86),
              s.height * (w.front ? 0.2 : 0.78),
            ),
            width: s.width * 0.17,
            height: s.height * 0.22,
          ),
          Radius.circular(s.width * 0.05),
        ),
        Paint()..color = colors[w] ?? ink.withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(TyrePainter old) =>
      old.ink != ink || Wheel.values.any((w) => old.colors[w] != colors[w]);
}
