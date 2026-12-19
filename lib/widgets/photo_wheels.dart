import 'package:flutter/material.dart';

import '../services/car_wheels.dart';

/// A round piece of a photo drawn [size] big: the part around [center],
/// turned by [angle]. With [tyre] it is a wheel in its well: below the axle
/// only the tyre is drawn, so the shadow on the ground isn't drawn twice.
class PhotoDisc extends StatelessWidget {
  const PhotoDisc({
    super.key,
    required this.image,
    required this.size,
    required this.center,
    required this.radius,
    this.angle = 0,
    this.tyre,
  });

  final ImageProvider image;
  final Size size;
  final Offset center;
  final double radius;
  final double angle;

  /// Radius of the tyre.
  final double? tyre;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 2 * radius,
    child: ClipPath(
      clipper: _DiscShape(radius, tyre),
      child: Transform.rotate(
        angle: angle,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: radius - center.dx,
              top: radius - center.dy,
              width: size.width,
              height: size.height,
              child: Image(
                image: image,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DiscShape extends CustomClipper<Path> {
  _DiscShape(this.radius, this.tyre);
  final double radius;
  final double? tyre;

  @override
  Path getClip(Size size) {
    final c = size.center(Offset.zero);
    Path circle(double r) =>
        Path()..addOval(Rect.fromCircle(center: c, radius: r));
    final tyre = this.tyre;
    if (tyre == null) return circle(radius);
    final top = Path()
      ..addRect(Rect.fromLTRB(0, 0, size.width, c.dy + tyre * 0.2));
    return Path.combine(
      PathOperation.union,
      circle(tyre),
      Path.combine(PathOperation.intersect, circle(radius), top),
    );
  }

  @override
  bool shouldReclip(_DiscShape old) => old.radius != radius || old.tyre != tyre;
}

/// The driver's own photo in layers, like the built-in car: the wells and
/// tyres stay put, the rims turn, and the body moves on its springs above.
class MovingPhoto extends StatelessWidget {
  const MovingPhoto({
    super.key,
    required this.image,
    required this.wheels,
    required this.flip,
    required this.wheelAngle,
    required this.pitch,
    required this.lift,
    this.tyreShare = tyre,
  });

  final ImageProvider image;
  final CarWheels wheels;
  final bool flip;

  /// How much bigger the tyre is than the rim on this photo: [tyre] unless
  /// the car was measured.
  final double tyreShare;

  /// Radians, clockwise as seen on screen.
  final double wheelAngle;

  /// Radians, clockwise as seen on screen.
  final double pitch;

  /// As [CarMotion.lift]; a photo moves half as much.
  final double lift;

  // Compared with the rim: the tyre around it, and the well around that.
  static const tyre = 1.32;
  static const _well = 1.65 / tyre; // compared with the tyre

  /// The tyre is cut out of the body a little bigger than it is: its soft
  /// edge then stays with the tyre, instead of riding up and down with the
  /// body as a thin ring beside it.
  static const edge = 1.04;

  /// How far past the tyre its still picture reaches, under the body. More
  /// than [edge], so the hole never slides off it, showing the background,
  /// as the body moves.
  static const _under = 1.12;

  @override
  Widget build(BuildContext context) {
    // Everything is drawn inside the flip, which turns these around.
    final way = flip ? -1.0 : 1.0;
    final a = wheels.left, b = wheels.right;
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Transform.flip(
        flipX: flip,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = box.biggest;
                  Widget disc(PhotoWheel w, bool well, double angle) {
                    final c = w.centerIn(size);
                    final t = w.radiusIn(size) * tyreShare;
                    final r = well ? t * _well : w.radiusIn(size);
                    return Positioned(
                      left: c.dx - r,
                      top: c.dy - r,
                      child: PhotoDisc(
                        image: image,
                        size: size,
                        center: c,
                        radius: r,
                        angle: angle,
                        tyre: well ? t * _under : null,
                      ),
                    );
                  }

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final w in wheels.both) disc(w, true, 0),
                      for (final w in wheels.both)
                        disc(w, false, wheelAngle * way),
                    ],
                  );
                },
              ),
            ),
            Transform.translate(
              offset: Offset(0, lift * 0.5),
              child: Transform.rotate(
                angle: pitch * way,
                // Turns about the middle of the axles.
                alignment: Alignment(a.x + b.x - 1, a.y + b.y - 1),
                child: ClipPath(
                  clipper: _TyreHoles(wheels, tyreShare),
                  child: Image(
                    image: image,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TyreHoles extends CustomClipper<Path> {
  _TyreHoles(this.wheels, this.tyre);
  final CarWheels wheels;
  final double tyre;

  @override
  Path getClip(Size size) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    for (final w in wheels.both) {
      p.addOval(
        Rect.fromCircle(
          center: w.centerIn(size),
          radius: w.radiusIn(size) * tyre * MovingPhoto.edge,
        ),
      );
    }
    return p;
  }

  @override
  bool shouldReclip(_TyreHoles old) => old.wheels != wheels || old.tyre != tyre;
}
