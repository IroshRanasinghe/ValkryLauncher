import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/drive_tracker.dart';

import '../services/car_list.dart';
import '../services/car_wheels.dart';
import '../services/headlights.dart';
import '../services/settings.dart';
import 'car_lamps.dart';
import 'dash_card.dart';
import 'painted_car.dart';
import 'photo_wheels.dart';

/// The sides of the car that can be shown, in the order it turns.
enum CarSide {
  right(0, 'Right side'),
  front(90, 'Front'),
  left(180, 'Left side'),
  rear(270, 'Rear');

  const CarSide(this.angle, this.label);

  /// How far the car has turned from its right side, in degrees.
  final int angle;
  final String label;

  /// Front or rear: the car is narrow and its wheels can't be seen turning.
  bool get isEnd => this == front || this == rear;
}

/// What the driver sees with the car turned to [angle]: a side, or the corner
/// between two.
String viewLabel(int angle) {
  final a = angle % 360;
  for (final side in CarSide.values) {
    if (side.angle == a) return side.label;
  }
  return '${a < 180 ? 'Front' : 'Rear'} ${a < 90 || a > 270 ? 'right' : 'left'}';
}

/// A colour the built-in cars can be painted in. Each car lists the ones it
/// came in (see [ListedCar.paints]).
class PaintColour {
  const PaintColour(this.name, this.color, {this.curve});
  final String name;
  final Color color;

  /// Turns a grey side photo into this paint; null for grey itself.
  final PaintCurve? curve;
}

const paintColours = <PaintColour>[
  PaintColour(
    'blue',
    Color(0xFF2F6DB5),
    curve: PaintCurve(
      '05111c252c333a424e637c94abc0d4e0e6',
      '172d445768778695a4b5c8d8e5f0f8fdff',
      '3b5c83a6c5e1f6fdfeffffffffffffffff',
    ),
  ),
  PaintColour(
    'red',
    Color(0xFFC8283A),
    curve: PaintCurve(
      '3a587fa4c4e2f7fefefeffffffffffffff',
      '030b13191e23282e394e69839db6ccdee7',
      '05101c252d353d4450647d96adc3d6e6ee',
    ),
  ),
  PaintColour(
    'orange',
    Color(0xFFE0703A),
    curve: PaintCurve(
      '416a99c0e2f7fefefeffffffffffffffff',
      '122d475a6a7a8a98a6b7c8d8e5f0f6fafc',
      '05111d262e353b4350647c93aac0d2dce0',
    ),
  ),
  PaintColour(
    'yellow',
    Color(0xFFE0B83A),
    curve: PaintCurve(
      '3e6c9ec4e3f7feffffffffffffffffffff',
      '2e567e9db8d0e7f7fefefeffffffffffff',
      '05121e272e343b424d607890a7bdcfd7d7',
    ),
  ),
  PaintColour(
    'lime',
    Color(0xFFA6C24A),
    curve: PaintCurve(
      '264c728fa8c0d6e9f7fdfefefefeffffff',
      '325b87a9c6e1f5feffffffffffffffffff',
      '071828343d464f5864768ca2b6cad8dede',
    ),
  ),
  PaintColour(
    'plum',
    Color(0xFF6A4470),
    curve: PaintCurve(
      '1c324c61748697a7b8cadceaf5fcffffff',
      '0a1b2d3a46525c677589a0b4c6d7e4eef4',
      '203650667b8ea1b2c4d5e6f3fbfeffffff',
    ),
  ),
  PaintColour(
    'darkplum',
    Color(0xFF3E2440),
    curve: PaintCurve(
      '101c2b3946525e6a788ca4b9ccddebf6fd',
      '040e1820272e353e4a5f7a93abc2d6e6f0',
      '121e2d3c4956636f7e92a9bed0e1eef9fe',
    ),
  ),
  PaintColour(
    'white',
    Color(0xFFEDEDEF),
    curve: PaintCurve(
      '5183b2d2eafaffffffffffffffffffffff',
      '5183b2d2eafaffffffffffffffffffffff',
      '5183b3d3ecfaffffffffffffffffffffff',
    ),
  ),
  PaintColour(
    'silver',
    Color(0xFFB4B6BA),
    curve: PaintCurve(
      '345e87a4bcd2e6f6feffffffffffffffff',
      '366089a6bfd5eaf8feffffffffffffffff',
      '38628cabc4daeefaffffffffffffffffff',
    ),
  ),
  PaintColour('grey', Color(0xFF5E5E62)),
  PaintColour(
    'black',
    Color(0xFF1E1E22),
    curve: PaintCurve(
      '060f18202830373e4a607b95aec4d8eaf6',
      '060f1820272f363e4a607a94adc4d8eaf6',
      '09101a232c333b4450668099b2c8dcecf8',
    ),
  ),
];

PaintColour? _colour(String name) {
  for (final c in paintColours) {
    if (c.name == name) return c;
  }
  return null;
}

/// One built-in car in one of its paints: everything needed to draw it.
@immutable
class CarPaint {
  const CarPaint._(this.car, this.name, this._colour);

  final ListedCar car;
  final String name;
  final PaintColour _colour;

  /// The maker's name for the paint.
  String get label => car.paints[name] ?? name;
  Color get color => _colour.color;

  /// Turns the grey side photo into this paint; null for grey itself.
  PaintCurve? get curve => _colour.curve;

  /// Front and rear pictures exist for this paint.
  bool get hasEnds => car.endPaints.contains(name);

  /// Pictures all the way round exist for this paint, so it turns smoothly.
  bool get turns => car.turnPaints.contains(name);

  /// Degrees between those pictures.
  static const turnStep = 5;

  /// The picture nearest to [angle], in degrees from 0 up to 360.
  static int nearestStep(num angle) =>
      (angle / turnStep).round() * turnStep % 360;

  List<CarSide> get sides => [
    for (final side in CarSide.values)
      if (hasEnds || !side.isEnd) side,
  ];

  String get _folder => car.folder;
  String get _photo => '$_folder/grey.webp';

  /// A picture inside the app, or in the folder a car file was unpacked to.
  static ImageProvider _image(String path) =>
      path.startsWith('/') ? FileImage(File(path)) : AssetImage(path);

  /// The left side is mirrored when drawn: the right side's picture, or the
  /// car's own left side (also pointing right) when it has one.
  ImageProvider imageFor(CarSide side) {
    if (side.isEnd) return _image('$_folder/${name}_${side.name}.webp');
    if (side == CarSide.left && car.left) return _image('$_folder/left.webp');
    final curve = this.curve;
    if (curve == null) return _image(_photo);
    return PaintedCarImage(
      photo: _photo,
      mask: '$_folder/paint_mask.webp',
      paint: name,
      curve: curve,
    );
  }

  /// The picture of the car turned to [angle], a whole [turnStep]. Null for a
  /// paint without them, and at the four sides: those have their own photos,
  /// with lamps that light and wheels that turn.
  ImageProvider? turnImage(int angle) => !turns || angle % 90 == 0
      ? null
      : _image('$_folder/${name}_turn/${'$angle'.padLeft(3, '0')}.webp');

  /// The small picture for [angle], any whole degree, shown while turning:
  /// an asset, or a file when it starts with /.
  String moveAsset(int angle) =>
      '$_folder/${name}_move/${'$angle'.padLeft(3, '0')}.webp';

  /// Its wheels, where the driver's own photo keeps them.
  CarWheels get wheels {
    final w = car.wheels;
    return CarWheels(
      PhotoWheel(w[0], w[1], w[2]),
      PhotoWheel(w[3], w[4], w[5]),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CarPaint && other.car.id == car.id && other.name == name;

  @override
  int get hashCode => Object.hash(car.id, name);

  @override
  String toString() => 'CarPaint(${car.id}, $name)';
}

/// Every paint of [car], in the order it is offered.
List<CarPaint> paintsOf(ListedCar car) => [
  for (final name in car.paints.keys)
    if (car.colour != null
            ? PaintColour(name, Color(car.colour!))
            : _colour(name)
        case final c?)
      CarPaint._(car, name, c),
];

/// [car]'s paint [name] (the Aqua for no car), or null when there is none.
CarPaint? builtInPaint(String? car, String? name) {
  final listed = listedCar(car);
  if (listed == null || name == null) return null;
  for (final p in paintsOf(listed)) {
    if (p.name == name) return p;
  }
  return null;
}

/// The Toyota Aqua's paints.
List<CarPaint> get aquaPaints => paintsOf(toyotaAqua);

/// The Toyota Aqua's paint [name].
CarPaint? aquaPaint(String? name) => builtInPaint(toyotaAqua.id, name);

/// The car on the home screen: your own photo, or the built-in Toyota Aqua
/// photo in the chosen paint.
class CarView extends StatelessWidget {
  const CarView({
    super.key,
    required this.color,
    required this.night,
    this.motion = CarMotion.still,
    this.side = CarSide.right,
    this.turn,
    this.moving,
    this.lights,
    this.example,
  });

  final Color color;
  final bool night;

  /// Wheel turn and body movement while driving.
  final CarMotion motion;

  /// The side of the built-in car to show. An own photo has only one.
  final CarSide side;

  /// The angle to show between two sides, instead of [side]. Only for paints
  /// with pictures all the way round.
  final int? turn;

  /// While the car is being turned: the small picture to draw instead, and
  /// the exact angle it has reached, for its shadow.
  final (ui.Image, double)? moving;

  /// Shows the built-in car's lamps on or off. Normally null: they follow the
  /// real headlights. An own photo has no lamps we could find.
  final bool? lights;

  /// Shows the built-in car in this paint, whatever the driver chose.
  final CarPaint? example;

  /// Loads the wheel pictures before the car first moves, so they don't blink.
  static void precacheWheels(BuildContext context) {
    for (final image in const [
      _MovingAqua._rimImage,
      _MovingAqua._frontBrake,
      _MovingAqua._rearBrake,
    ]) {
      precacheImage(image, context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final own = AppSettings.instance.carImagePath;
    if (example == null && own != null && File(own).existsSync()) {
      final wheels = AppSettings.instance.carWheels;
      if (wheels != null && !motion.isStill) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _PhotoShadowPainter()),
            ),
            MovingPhoto(
              image: FileImage(File(own)),
              wheels: wheels,
              flip: AppSettings.instance.carImageFlip,
              wheelAngle: motion.wheelAngle,
              pitch: motion.pitch,
              lift: motion.lift,
            ),
          ],
        );
      }
      // Wheels not set: the whole picture tilts.
      return Transform.translate(
        offset: Offset(0, motion.lift * 0.5),
        child: Transform.rotate(
          angle: motion.pitch,
          origin: const Offset(0, 40),
          child: _Photo(
            image: FileImage(File(own)),
            id: own,
            flip: AppSettings.instance.carImageFlip,
          ),
        ),
      );
    }
    final paint = example ?? AppSettings.instance.carPaint;
    if (moving case (final picture, final angle)) {
      return AspectRatio(
        aspectRatio: _MovingAqua._w / _MovingAqua._h,
        child: CustomPaint(
          painter: _PhotoShadowPainter(_PhotoShadowPainter.widthAt(angle)),
          child: RawImage(
            image: picture,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
      );
    }
    final turn = this.turn;
    final between = turn == null ? null : paint?.turnImage(turn);
    if (turn != null && between != null) {
      return Transform.flip(
        flipX: false, // in the same place as the sides, see [id] below
        child: _Photo(
          image: between,
          id: paint!.name,
          flip: false,
          shadowWidth: _PhotoShadowPainter.widthAt(turn),
          lift: motion.lift / _MovingAqua._h,
        ),
      );
    }
    if (paint != null) {
      final car = paint.car;
      final lamps = car.lamps
          ? CarLamps(side: side, night: night, on: lights)
          : null;
      final image = paint.imageFor(side);
      // One id for every view of a paint that turns smoothly: the last picture
      // then stays on screen until the next has loaded, so the car never
      // blinks.
      final id = paint.turns
          ? paint.name
          : '${paint.name}_${side.isEnd ? side.name : 'side'}';
      if (side.isEnd) {
        // From the front or rear only the bumps of the road can be seen.
        return Transform.flip(
          flipX: false,
          child: _Photo(
            image: image,
            id: id,
            flip: false,
            shadowWidth: _PhotoShadowPainter.endWidth,
            lift: motion.lift / _MovingAqua._h,
            lamps: lamps,
          ),
        );
      }
      if (motion.isStill) {
        return Transform.flip(
          flipX: side == CarSide.left,
          child: _Photo(image: image, id: id, flip: false, lamps: lamps),
        );
      }
      if (!car.rims) {
        // No rim pictures: a round piece of the photo turns, as on an own
        // photo.
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _PhotoShadowPainter()),
            ),
            MovingPhoto(
              image: image,
              wheels: paint.wheels,
              flip: side == CarSide.left,
              wheelAngle: motion.wheelAngle,
              pitch: motion.pitch,
              lift: motion.lift,
              tyreShare: paint.car.tyre ?? MovingPhoto.tyre,
            ),
          ],
        );
      }
      return Transform.flip(
        flipX: side == CarSide.left,
        child: _MovingAqua(
          image: image,
          motion: motion,
          lamps: lamps ?? const SizedBox.expand(),
        ),
      );
    }
    // No picture chosen yet.
    return AspectRatio(
      aspectRatio: 320 / 120,
      child: Center(
        child: Icon(
          Icons.directions_car_outlined,
          size: 64,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

/// How the car on screen moves at one moment.
class CarMotion {
  const CarMotion({this.wheelAngle = 0, this.pitch = 0, this.lift = 0});

  /// Wheel turn in radians.
  final double wheelAngle;

  /// Body tilt in radians: positive dips the nose (car faces right).
  final double pitch;

  /// Body rise in photo pixels (1200 px wide picture): negative is up.
  final double lift;

  static const still = CarMotion();
  bool get isStill => wheelAngle == 0 && pitch == 0 && lift == 0;
}

/// The built-in Aqua photo in layers so it can move like a real car: the
/// wheel wells, tyres and brakes stay put, the rims turn in front of the
/// brakes, and the body (with the wheels cut out) tilts and bounces on its
/// springs above them.
class _MovingAqua extends StatelessWidget {
  const _MovingAqua({
    required this.image,
    required this.motion,
    required this.lamps,
  });

  final ImageProvider image;
  final CarMotion motion;
  final Widget lamps;

  // Measured on the 1200 × 474 photos (every paint is the same picture).
  static const _w = 1200.0, _h = 474.0;
  static const _wheels = [Offset(191, 381), Offset(968, 381)];
  static const _hole = 92.0, _well = 114.0;

  /// Exact centres of the rims (68 px radius): turned around any other point
  /// they wobble. Only the rim turns: the black tyre looks the same at every
  /// angle, but its uneven edge and the light on it would be seen going round.
  static const _rims = [
    (Offset(189.75, 380.5), _rearBrake),
    (Offset(968.45, 380.2), _frontBrake),
  ];

  /// Half the size of the rim and brake pictures, in photo pixels.
  static const _rim = 74.0;

  /// The rim with see-through gaps between its spokes, the same for every
  /// wheel and paint, and what is seen through them: only the front brake has
  /// its caliper in view. Cut from the photo, so it matches the parked car.
  static const _rimImage = AssetImage('$_folder/wheel_rim.webp');
  static const _frontBrake = AssetImage('$_folder/wheel_brake_front.webp');
  static const _rearBrake = AssetImage('$_folder/wheel_brake_rear.webp');
  // Only the Aqua has rim pictures so far (see [ListedCar.rims]).
  static const _folder = 'assets/cars/aqua_photo';

  static const _pivot = Offset(580, 381);

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: _w / _h,
    child: LayoutBuilder(
      builder: (context, box) {
        final k = box.maxWidth / _w;
        Widget photo() => Image(
          image: image,
          width: _w * k,
          height: _h * k,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );
        Widget around(Offset c, double r, Widget child) => Positioned(
          left: (c.dx - r) * k,
          top: (c.dy - r) * k,
          width: 2 * r * k,
          height: 2 * r * k,
          child: child,
        );
        // The round piece of the photo with a wheel in its well.
        Widget well(Offset c) => around(
          c,
          _well,
          PhotoDisc(
            image: image,
            size: Size(_w * k, _h * k),
            center: c * k,
            radius: _well * k,
            tyre: _hole * k,
          ),
        );
        Widget part(ImageProvider image) => Image(
          image: image,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _PhotoShadowPainter()),
            ),
            for (final c in _wheels) well(c),
            for (final (c, brake) in _rims) ...[
              around(c, _rim, part(brake)),
              around(
                c,
                _rim,
                Transform.rotate(
                  angle: motion.wheelAngle,
                  child: part(_rimImage),
                ),
              ),
            ],
            Transform.translate(
              offset: Offset(0, motion.lift * k),
              child: Transform.rotate(
                angle: motion.pitch,
                origin: Offset(
                  (_pivot.dx - _w / 2) * k,
                  (_pivot.dy - _h / 2) * k,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipPath(clipper: _WheelHoles(k), child: photo()),
                    Positioned.fill(child: lamps),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The whole photo except the two tyres.
class _WheelHoles extends CustomClipper<Path> {
  _WheelHoles(this.k);
  final double k;

  @override
  Path getClip(Size size) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    for (final c in _MovingAqua._wheels) {
      p.addOval(Rect.fromCircle(center: c * k, radius: _MovingAqua._hole * k));
    }
    return p;
  }

  @override
  bool shouldReclip(_WheelHoles old) => old.k != k;
}

/// A car photo (the driver's own or the built-in Aqua), with a ground shadow.
class _Photo extends StatelessWidget {
  const _Photo({
    required this.image,
    required this.id,
    required this.flip,
    this.shadowWidth = _PhotoShadowPainter.sideWidth,
    this.lift = 0,
    this.lamps,
  });

  final ImageProvider image;
  final String id;
  final bool flip;

  /// Shadow width as a share of the picture's width.
  final double shadowWidth;

  /// How far the car sits from its place, as a share of its height:
  /// negative is up. The shadow stays on the ground.
  final double lift;

  /// Drawn over the picture and moving with it.
  final Widget? lamps;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: CustomPaint(painter: _PhotoShadowPainter(shadowWidth)),
      ),
      FractionalTranslation(
        translation: Offset(0, lift),
        child: Transform.flip(
          flipX: flip,
          child: Image(
            image: image,
            key: ValueKey(id),
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => const AspectRatio(
              aspectRatio: 2.4,
              child: Center(child: Icon(Icons.broken_image_outlined, size: 64)),
            ),
          ),
        ),
      ),
      if (lamps != null)
        Positioned.fill(
          child: FractionalTranslation(
            translation: Offset(0, lift),
            child: lamps,
          ),
        ),
    ],
  );
}

class _PhotoShadowPainter extends CustomPainter {
  const _PhotoShadowPainter([this.width = sideWidth]);

  static const sideWidth = 0.98, endWidth = 0.47;

  /// For a car turned to [angle] degrees.
  static double widthAt(num angle) {
    final a = angle * math.pi / 180;
    return math.min(
      sideWidth,
      sideWidth * math.cos(a).abs() + endWidth * math.sin(a).abs(),
    );
  }

  /// Share of the picture's width.
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.93),
        width: size.width * width,
        height: size.height * 0.1,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.015),
    );
  }

  @override
  bool shouldRepaint(_PhotoShadowPainter old) => old.width != width;
}

/// Glides between the speeds the GPS gives about once a second, so whatever
/// is moved by it speeds up and slows down without jumps.
class SmoothSpeed {
  SmoothSpeed(this.value);

  /// m/s
  double value;
  double _rate = 0;

  static const _stiffness = 3.0; // settles in about 1.5 s

  bool get isStopped => value == 0 && _rate == 0;

  /// Moves [dt] seconds closer to [target]. Comes to a full stop at 0.
  void step(double target, double dt) {
    // The GPS reads a little speed while parked.
    if (target <= 0.3) target = 0;
    _rate +=
        ((target - value) * _stiffness * _stiffness - 2 * _stiffness * _rate) *
        dt;
    value += _rate * dt;
    if (value < 0 || (target == 0 && value < 0.02)) {
      value = 0;
      _rate = 0;
    }
  }
}

/// How fast the wheels turn on screen at [speed] m/s, in radians a second:
/// true to life (0.3 m tyre radius) at a crawl, then rising ever more gently
/// towards a limit, as faster spokes would seem to flicker or turn backwards.
double wheelTurnRate(double speed) {
  const limit = 9.0;
  return limit * (1 - math.exp(-speed / 0.3 / limit));
}

/// The car on a glossy floor: car, orange floor light streak, and a faded
/// mirror reflection underneath. While driving the wheels turn, the body
/// moves on its springs and, at night, the road slides past in the lights.
class CarStage extends StatefulWidget {
  const CarStage({
    super.key,
    required this.color,
    required this.night,
    this.side = CarSide.right,
    this.turn,
    this.floorLight = true,
  });

  final Color color;
  final bool night;

  /// The side of the built-in car to show.
  final CarSide side;

  /// The angle to show between two sides, see [CarView.turn].
  final int? turn;

  /// The streak of light under the car; off when a layout draws its own.
  final bool floorLight;

  /// Off in screenshot tests, so every picture comes out the same.
  static bool animate = true;

  /// When set, every car on screen plays a short pretend drive (pull away,
  /// cruise, brake) so the movement can be seen while parked.
  static final demoStart = ValueNotifier<DateTime?>(null);
  static const demoLength = Duration(seconds: 13);

  static void playDemo() {
    final start = DateTime.now();
    demoStart.value = start;
    Future.delayed(demoLength, () {
      if (demoStart.value == start) demoStart.value = null;
    });
  }

  /// Speed (m/s) and acceleration (m/s²) [t] seconds into the pretend drive.
  static (double, double) demoAt(double t) {
    const top = 50 / 3.6;
    if (t < 1) return (0, 0);
    if (t < 5) return (top * (t - 1) / 4, top / 4); // pull away
    if (t < 8.5) return (top, 0); // cruise
    if (t < 11) return (top * (1 - (t - 8.5) / 2.5), -top / 2.5); // brake
    return (0, 0);
  }

  @override
  State<CarStage> createState() => _CarStageState();
}

class _CarStageState extends State<CarStage>
    with SingleTickerProviderStateMixin {
  static const _reflection = 0.22; // share of car height shown mirrored

  Ticker? _ticker; // made the first time the car moves
  Duration _last = Duration.zero;
  final _drive = DriveTracker.instance;
  final _settings = AppSettings.instance;

  // Speed and acceleration from the GPS (about once a second)
  double _speed = 0; // m/s
  double _accel = 0; // m/s²
  DateTime _speedAt = DateTime.now();

  // State drawn on screen
  late final SmoothSpeed _shown;
  double _wheel = 0, _road = 0, _bouncePhase = 0;
  double _pitch = 0, _pitchVel = 0;

  @override
  void initState() {
    super.initState();
    _drive.addListener(_onSpeed);
    _settings.addListener(_onSettings);
    CarStage.demoStart.addListener(_onDemo);
    _speed = _drive.speedKmh / 3.6;
    _shown = SmoothSpeed(_speed > 0.3 ? _speed : 0);
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CarView.precacheWheels(context);
  }

  @override
  void dispose() {
    _drive.removeListener(_onSpeed);
    _settings.removeListener(_onSettings);
    CarStage.demoStart.removeListener(_onDemo);
    _ticker?.dispose();
    super.dispose();
  }

  void _onSettings() {
    // A new car or picture shows at once, whoever holds the stage.
    if (mounted) setState(() {});
    _wake();
  }

  void _onDemo() {
    if (CarStage.demoStart.value == null) {
      // Back to the real speed.
      _speed = _drive.speedKmh / 3.6;
      _accel = 0;
    }
    _wake();
  }

  void _onSpeed() {
    if (CarStage.demoStart.value != null) return;
    final now = DateTime.now();
    final v = _drive.speedKmh / 3.6;
    final dt = now.difference(_speedAt).inMilliseconds / 1000;
    if (dt > 0.15) {
      _accel = ((v - _speed) / dt).clamp(-8.0, 8.0);
      _speedAt = now;
    }
    _speed = v;
    _wake();
  }

  bool get _moves =>
      _settings.turningWheels || _settings.bodyMovement || _nightRoad;

  /// An own photo has one side, whatever the built-in car was turned to.
  CarSide get _side =>
      _settings.carImagePath == null ? widget.side : CarSide.right;
  int? get _turn => _settings.carImagePath == null ? widget.turn : null;

  /// Lit by the headlights, so not while they're known to be off.
  bool get _nightRoad =>
      _settings.nightRoad && widget.night && Headlights.instance.on != false;

  void _wake() {
    if (!CarStage.animate || !mounted) return;
    final demo = CarStage.demoStart.value != null;
    if (demo ||
        (_moves &&
            (_speed > 0.3 || !_shown.isStopped || _pitch.abs() > 0.0005))) {
      final ticker = _ticker ??= createTicker(_tick);
      if (!ticker.isActive) {
        _last = Duration.zero;
        ticker.start();
      }
    }
  }

  void _tick(Duration t) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : ((t - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = t;
    final s = _settings;
    // The GPS gives speed once a second: without a new reading for a while,
    // the car is no longer speeding up or slowing down.
    final demo = CarStage.demoStart.value;
    if (demo != null) {
      final t = DateTime.now().difference(demo).inMilliseconds / 1000;
      final (v, a) = CarStage.demoAt(t);
      _speed = v;
      _accel = a;
    } else if (DateTime.now().difference(_speedAt).inMilliseconds > 2500) {
      _accel = 0;
    }

    _shown.step(_speed, dt);
    _wheel += wheelTurnRate(_shown.value) * dt;
    _road += _shown.value * dt;

    // Body on a spring: braking dips the nose, pulling away sinks the back.
    final amount = _accel < 0 ? s.brakeDive : s.accelSquat;
    final target = s.bodyMovement
        ? (-_accel * 0.008 * amount / 100).clamp(-0.035, 0.035)
        : 0.0;
    _pitchVel += ((target - _pitch) * 40 - _pitchVel * 7) * dt;
    _pitch += _pitchVel * dt;
    _bouncePhase += dt * (6 + _shown.value * 0.25);

    setState(() {});
    if (demo == null &&
        _speed <= 0.3 &&
        _shown.isStopped &&
        _pitch.abs() < 0.0005 &&
        _pitchVel.abs() < 0.001) {
      _pitch = 0;
      _pitchVel = 0;
      _ticker?.stop();
      setState(() {});
    }
  }

  CarMotion get _motion {
    if (!CarStage.animate) return CarMotion.still;
    final s = _settings;
    final moving = (_shown.value / 8).clamp(0.0, 1.0);
    final bounce = s.bodyMovement
        ? (math.sin(_bouncePhase) * 0.6 + math.sin(_bouncePhase * 2.7) * 0.4) *
              4.0 *
              moving *
              s.roadBounce /
              100
        : 0.0;
    return CarMotion(
      wheelAngle: s.turningWheels ? _wheel % (2 * math.pi) : 0,
      pitch: _pitch,
      lift: bounce.clamp(-6.0, 6.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final night = widget.night;
    final car = CarView(
      color: widget.color,
      night: night,
      motion: _motion,
      side: _side,
      turn: _turn,
    );
    final road =
        CarStage.animate &&
        _nightRoad &&
        !_shown.isStopped &&
        !_side.isEnd &&
        _turn == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        car,
        Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: _reflection,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, _reflection],
                    colors: [
                      Colors.white.withValues(alpha: night ? 0.22 : 0.28),
                      Colors.transparent,
                    ],
                  ).createShader(r),
                  child: Transform.flip(flipY: true, child: car),
                ),
              ),
            ),
            if (road)
              Positioned.fill(
                child: IgnorePointer(
                  child: Transform.flip(
                    flipX: _side == CarSide.left,
                    child: CustomPaint(painter: _NightRoadPainter(_road)),
                  ),
                ),
              ),
            if (widget.floorLight)
              Positioned(
                left: 0,
                right: 0,
                top: -10,
                height: 20,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: night ? 1 : 0),
                  duration: const Duration(milliseconds: 600),
                  builder: (_, n, _) =>
                      CustomPaint(painter: _FloorLightPainter(n)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Lane marks sliding backwards through the pool of the headlights.
class _NightRoadPainter extends CustomPainter {
  _NightRoadPainter(this.metres);

  final double metres;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Pool of light ahead of the car (the car faces right).
    final pool = Rect.fromLTWH(w * 0.45, 0, w * 0.75, h * 1.2);
    canvas.drawOval(
      pool,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF3D6).withValues(alpha: 0.22),
            const Color(0xFFFFF3D6).withValues(alpha: 0),
          ],
        ).createShader(pool),
    );
    // Dashes 3 m long every 9 m; 1 m of road is 110 px of the 1000 px stage.
    final scale = w / 1000 * 110;
    final gap = 9 * scale, dash = 3 * scale;
    final y = h * 0.55;
    var x = -((metres * scale) % gap);
    final fade = LinearGradient(
      colors: [
        Colors.white.withValues(alpha: 0),
        Colors.white.withValues(alpha: 0.05),
        Colors.white.withValues(alpha: 0.75),
        Colors.white.withValues(alpha: 0),
      ],
      stops: const [0, 0.45, 0.8, 1],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    final p = Paint()..shader = fade;
    while (x < w) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y - 2, dash, 4),
          const Radius.circular(2),
        ),
        p,
      );
      x += gap;
    }
  }

  @override
  bool shouldRepaint(_NightRoadPainter old) => old.metres != metres;
}

/// Thin orange light line on the floor that fades out at both ends.
class _FloorLightPainter extends CustomPainter {
  _FloorLightPainter(this.night) : tint = accent;

  final double night;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final rect = Rect.fromLTWH(0, y - 1, size.width, 2);
    final fade = LinearGradient(
      colors: [
        tint.withValues(alpha: 0),
        tint,
        tint,
        tint.withValues(alpha: 0),
      ],
      stops: const [0, 0.3, 0.7, 1],
    );
    // Soft glow
    canvas.drawRect(
      Rect.fromLTWH(0, y - 5, size.width, 10),
      Paint()
        ..shader = fade.createShader(rect)
        ..color = Colors.white.withValues(alpha: 0.35 + 0.35 * night)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // Core line
    canvas.drawRect(rect, Paint()..shader = fade.createShader(rect));
  }

  @override
  bool shouldRepaint(_FloorLightPainter old) =>
      old.night != night || old.tint != tint;
}
