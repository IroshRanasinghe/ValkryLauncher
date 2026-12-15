import 'package:flutter/material.dart';

import '../services/car_link.dart';
import '../services/drive_tracker.dart';
import '../services/settings.dart';
import 'dash_card.dart';

/// Car seen from above (front at the top). Open doors swing out in red.
class DoorDiagram extends StatelessWidget {
  const DoorDiagram({
    super.key,
    required this.open,
    this.size = 120,
    this.onTapDoor,
    this.openColor = alertRed,
  });

  /// Colour of open doors (white on the red alert banner).
  final Color openColor;

  final Set<Door> open;
  final double size;

  /// When set, tapping a door calls this (used by the simulation).
  final ValueChanged<Door>? onTapDoor;

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).colorScheme.onSurface;
    final painter = _DoorPainter(open: {...open}, body: body, red: openColor);
    final w = size * 0.75;
    final diagram = SizedBox(
      width: w,
      height: size,
      child: CustomPaint(painter: painter),
    );
    if (onTapDoor == null) return diagram;
    return GestureDetector(
      onTapUp: (d) {
        final door = _DoorPainter.hit(d.localPosition, Size(w, size));
        if (door != null) onTapDoor!(door);
      },
      child: diagram,
    );
  }
}

class _DoorPainter extends CustomPainter {
  _DoorPainter({required this.open, required this.body, required this.red});

  final Set<Door> open;
  final Color body;
  final Color red;

  /// Body occupies the middle of the box; doors swing into the side margins.
  static Rect _body(Size s) => Rect.fromLTWH(
    s.width * 0.22,
    s.height * 0.04,
    s.width * 0.56,
    s.height * 0.92,
  );

  static Door? hit(Offset p, Size s) {
    final b = _body(s);
    final y = (p.dy - b.top) / b.height;
    if (y < 0.2) return Door.hood;
    if (y > 0.82) return Door.boot;
    final left = p.dx < b.center.dx;
    final front = y < 0.52;
    return switch ((left, front)) {
      (true, true) => Door.fl,
      (false, true) => Door.fr,
      (true, false) => Door.rl,
      (false, false) => Door.rr,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = _body(size);
    final r = Radius.circular(b.width * 0.32);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.035
      ..strokeJoin = StrokeJoin.round
      ..color = body.withValues(alpha: 0.75);
    final fill = Paint()..color = body.withValues(alpha: 0.08);
    final rr = RRect.fromRectAndCorners(
      b,
      topLeft: r,
      topRight: r,
      bottomLeft: Radius.circular(b.width * 0.22),
      bottomRight: Radius.circular(b.width * 0.22),
    );
    canvas.drawRRect(rr, fill);
    canvas.drawRRect(rr, outline);

    // Glass: windscreen and rear window.
    final glass = Paint()..color = body.withValues(alpha: 0.22);
    final ws = Path()
      ..moveTo(b.left + b.width * 0.14, b.top + b.height * 0.30)
      ..lineTo(b.right - b.width * 0.14, b.top + b.height * 0.30)
      ..lineTo(b.right - b.width * 0.22, b.top + b.height * 0.40)
      ..lineTo(b.left + b.width * 0.22, b.top + b.height * 0.40)
      ..close();
    canvas.drawPath(ws, glass);
    final rw = Path()
      ..moveTo(b.left + b.width * 0.22, b.top + b.height * 0.70)
      ..lineTo(b.right - b.width * 0.22, b.top + b.height * 0.70)
      ..lineTo(b.right - b.width * 0.15, b.top + b.height * 0.78)
      ..lineTo(b.left + b.width * 0.15, b.top + b.height * 0.78)
      ..close();
    canvas.drawPath(rw, glass);

    final openPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.06
      ..color = red;

    // Side doors: hinge at the front edge, swing out ~45°.
    void door(bool left, double y0, double y1, Door d) {
      final x = left ? b.left : b.right;
      final top = Offset(x, b.top + b.height * y0);
      final len = b.height * (y1 - y0);
      if (open.contains(d)) {
        final dir = Offset(left ? -0.68 : 0.68, 0.73);
        canvas.drawLine(top, top + dir * len, openPaint);
        canvas.drawLine(
          top,
          Offset(x, b.top + b.height * y1),
          Paint()
            ..strokeWidth = size.width * 0.02
            ..color = red.withValues(alpha: 0.5),
        );
      } else {
        canvas.drawLine(
          Offset(x, b.top + b.height * y1),
          Offset(
            x + (left ? b.width * 0.08 : -b.width * 0.08),
            b.top + b.height * y1,
          ),
          outline,
        );
      }
    }

    door(true, 0.28, 0.52, Door.fl);
    door(false, 0.28, 0.52, Door.fr);
    door(true, 0.52, 0.74, Door.rl);
    door(false, 0.52, 0.74, Door.rr);

    // Bonnet and boot: highlighted area when open.
    final hl = Paint()..color = red.withValues(alpha: 0.85);
    if (open.contains(Door.hood)) {
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(
        Rect.fromLTRB(b.left, b.top, b.right, b.top + b.height * 0.24),
        hl,
      );
      canvas.restore();
    }
    if (open.contains(Door.boot)) {
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(
        Rect.fromLTRB(b.left, b.top + b.height * 0.84, b.right, b.bottom),
        hl,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DoorPainter old) =>
      old.body != body || old.red != red || !_sameSet(old.open, open);
}

bool _sameSet<T>(Set<T> a, Set<T> b) =>
    a.length == b.length && a.containsAll(b);

/// Home-screen banner for things that need attention now: an open door,
/// an overheating engine or a flat 12 V battery. Turns urgent when moving.
class CarAlert extends StatelessWidget {
  const CarAlert({super.key});

  @override
  Widget build(BuildContext context) {
    final link = CarLink.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        link,
        AppSettings.instance,
        DriveTracker.instance,
      ]),
      builder: (context, _) {
        final banner = _pick(link);
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, -0.4),
                end: Offset.zero,
              ).animate(a),
              child: c,
            ),
          ),
          child: banner ?? const SizedBox.shrink(),
        );
      },
    );
  }

  Widget? _pick(CarLink link) {
    final moving = link.moving;
    if (link.overheating) {
      return _Banner(
        key: const ValueKey('hot'),
        urgent: true,
        leading: const Icon(
          Icons.thermostat_rounded,
          color: Colors.white,
          size: 52,
        ),
        title: 'Engine overheating  ·  ${link.coolant!.round()}°C',
        detail: 'Pull over safely and switch the engine off',
      );
    }
    if (link.anyOpen && AppSettings.instance.doorAlerts) {
      final doors = Door.values.where(link.open.contains).toList();
      return _Banner(
        key: ValueKey('doors${doors.length}$moving'),
        urgent: moving,
        leading: DoorDiagram(
          open: link.open,
          size: 72,
          openColor: Colors.white,
        ),
        title: doors.length == 1
            ? '${doors.first.label} open'
            : '${doors.length} doors open',
        detail: doors.length == 1
            ? (moving
                  ? 'Close it before driving on'
                  : 'Close it before you drive')
            : doors.map((d) => d.label).join(' · '),
      );
    }
    if (link.lowBattery) {
      return _Banner(
        key: const ValueKey('battery'),
        urgent: false,
        leading: const Icon(
          Icons.battery_alert_rounded,
          color: Colors.white,
          size: 48,
        ),
        title: '12 V battery low  ·  ${link.voltage!.toStringAsFixed(1)} V',
        detail: 'It may not start next time. Have it checked.',
      );
    }
    return null;
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.urgent,
    required this.leading,
    required this.title,
    required this.detail,
  });

  final bool urgent;
  final Widget leading;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Material(
    color: urgent ? alertRed : const Color(0xFF2A1416),
    elevation: 10,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 24, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: alertRed, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Theme(
            data: ThemeData(brightness: Brightness.dark),
            child: leading,
          ),
          const SizedBox(width: 14),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
