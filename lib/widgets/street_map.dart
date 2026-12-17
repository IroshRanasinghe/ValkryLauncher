// A street map in the colours of the Cockpit and Neon home screens,
// drawn from street data so every road can have its own colour and width.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/drive_tracker.dart';
import '../services/map_tiles.dart';
import '../services/vector_tile.dart';
import 'live_map.dart';

class StreetMapColors {
  const StreetMapColors({
    required this.land,
    required this.green,
    required this.water,
    required this.main,
    required this.road,
    required this.street,
    required this.small,
    required this.rail,
    required this.label,
  });

  final Color land, green, water;

  /// Highways and A roads, other through roads, streets, driveways and paths.
  final Color main, road, street, small;
  final Color rail, label;
}

/// Follows the car, north up. Like [LiveMap] it can't be moved by a finger;
/// a tap opens the navigation app.
class StreetMap extends StatelessWidget {
  const StreetMap({
    super.key,
    required this.colors,
    required this.accent,
    this.car = Alignment.center,
    this.creditRight = 8,
  });

  final StreetMapColors colors;
  final Color accent;

  /// Where on the map the car is.
  final Alignment car;

  /// How far the map credit is from the right edge.
  final double creditRight;

  @override
  Widget build(BuildContext context) {
    final drive = DriveTracker.instance;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: LiveMap.openNav,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: ListenableBuilder(
                listenable: drive,
                builder: (context, _) {
                  final p = drive.lastPosition;
                  return CustomPaint(
                    painter: _StreetPainter(
                      lat: p?.latitude ?? LiveMap.fallback.latitude,
                      lon: p?.longitude ?? LiveMap.fallback.longitude,
                      car: car,
                      colors: colors,
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            right: creditRight,
            bottom: 4,
            child: Text(
              '© OpenStreetMap · OpenMapTiles',
              style: TextStyle(
                fontSize: 7.5,
                color: colors.label.withValues(alpha: 0.5),
              ),
            ),
          ),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: drive,
              builder: (context, _) => Align(
                alignment: car,
                child: drive.lastPosition == null
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Transform.scale(
                          scale: 0.8,
                          child: LocationChip(color: accent),
                        ),
                      )
                    : Transform.rotate(
                        angle: (drive.headingDeg ?? 0) * math.pi / 180,
                        child: CustomPaint(
                          size: const Size(22, 26),
                          painter: _ArrowPainter(accent),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreetPainter extends CustomPainter {
  _StreetPainter({
    required this.lat,
    required this.lon,
    required this.car,
    required this.colors,
  }) : super(repaint: MapTiles.instance);

  final double lat, lon;
  final Alignment car;
  final StreetMapColors colors;

  static const _square = DrawnTile.size;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawColor(colors.land, BlendMode.src);
    final (cx, cy) = tileAt(lat, lon, MapTiles.zoom);
    final at = car.alongSize(size);
    // Top left of the screen, counted in squares.
    final left = cx - at.dx / _square, top = cy - at.dy / _square;
    final tiles = <(Offset, DrawnTile)>[];
    for (var x = left.floor(); x <= left + size.width / _square; x++) {
      for (var y = top.floor(); y <= top + size.height / _square; y++) {
        final t = MapTiles.instance.tile(x, y);
        if (t == null) continue;
        tiles.add((Offset((x - left) * _square, (y - top) * _square), t));
      }
    }

    // One kind at a time over all squares, so roads join up at the seams.
    void draw(MapKind kind, Color color, [double? width]) {
      final paint = Paint()..color = color;
      if (width != null) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      for (final (origin, t) in tiles) {
        final path = t.paths[kind];
        if (path == null) continue;
        canvas
          ..save()
          ..translate(origin.dx, origin.dy)
          ..drawPath(path, paint)
          ..restore();
      }
    }

    final c = colors;
    draw(MapKind.green, c.green);
    draw(MapKind.water, c.water);
    draw(MapKind.stream, c.water, 4);
    draw(MapKind.path, c.small, 1.6);
    draw(MapKind.rail, c.rail, 2.6);
    draw(MapKind.service, c.small, 3);
    // Dark edges first, so crossings stay open.
    draw(MapKind.street, c.land, 8.5);
    draw(MapKind.road, c.land, 19);
    draw(MapKind.street, c.street, 6);
    draw(MapKind.main, c.land, 22);
    draw(MapKind.road, c.road, 15.5);
    draw(MapKind.main, c.main, 18.5);

    _labels(canvas, size, at, tiles);
    canvas.restore();
  }

  void _labels(
    Canvas canvas,
    Size size,
    Offset car,
    List<(Offset, DrawnTile)> tiles,
  ) {
    final all = [
      for (final (origin, t) in tiles)
        for (final l in t.labels)
          (origin + Offset(l.x * _square, l.y * _square), l),
    ]..sort((a, b) => a.$2.rank.compareTo(b.$2.rank));
    // Nothing is written over the car or over another name.
    final taken = [Rect.fromCenter(center: car, width: 36, height: 36)];
    for (final (p, l) in all) {
      if (!(Offset.zero & size).inflate(60).contains(p)) continue;
      TextPainter text(Paint paint) => TextPainter(
        text: TextSpan(
          text: l.text,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            foreground: paint,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final edge = text(
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..color = colors.land,
      );
      final box = Rect.fromCenter(
        center: p,
        width: edge.width + 8,
        height: edge.height + 4,
      );
      if (!taken.any(box.overlaps)) {
        taken.add(box);
        final fill = text(Paint()..color = colors.label);
        final o = p - Offset(edge.width / 2, edge.height / 2);
        edge.paint(canvas, o);
        fill.paint(canvas, o);
        fill.dispose();
      }
      edge.dispose();
    }
  }

  @override
  bool shouldRepaint(_StreetPainter old) =>
      old.lat != lat ||
      old.lon != lon ||
      old.car != car ||
      old.colors != colors;
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w / 2, 1)
      ..lineTo(w - 1, h - 1)
      ..lineTo(w / 2, h * 0.78)
      ..lineTo(1, h - 1)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
}
