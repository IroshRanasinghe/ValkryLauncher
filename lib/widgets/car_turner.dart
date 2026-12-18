import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/settings.dart';
import 'car_view.dart';
import 'dash_card.dart';
import 'turn_pictures.dart';

/// The built-in car in Settings: swipe it, or use the arrows, to turn it. The
/// view it stops on is saved and shown on the home screen.
///
/// A paint with pictures all the way round follows the finger and runs on a
/// little when flicked. Other paints swing from one side to the next.
class CarTurner extends StatefulWidget {
  const CarTurner({super.key, required this.night, this.heading});

  final bool night;

  /// Shown above the car with the arrows beside it, to save height. Without
  /// it the arrows and a hint go under the car.
  final Widget? heading;

  /// Width / height of the built-in car pictures.
  static const pictureShape = 1200 / 474;

  @override
  State<CarTurner> createState() => _CarTurnerState();
}

class _CarTurnerState extends State<CarTurner>
    with SingleTickerProviderStateMixin {
  /// The share of the car's width that counts as a swipe.
  static const _swipe = 0.14;

  final _settings = AppSettings.instance;
  late final _turning = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _turning,
    curve: const Cubic(.3, .1, .2, 1),
  );

  CarSide? _from; // the side turning away
  int _direction = 1;
  double _dragged = 0;
  bool _swiped = false; // this swipe has already turned the car
  String? _cached; // paint whose pictures are loaded

  // For paints that turn smoothly. The angle on screen; it can pass 360.
  late double _angle = _settings.carAngle.toDouble();
  double _spinFrom = 0, _spinTo = 0;
  bool _spinning = false, _held = false;
  TurnPictures? _pictures;

  /// The sharp picture for where the car stops isn't loaded yet: the small
  /// one stays meanwhile.
  bool _sharpening = false;

  /// One swipe across the whole car turns it this far.
  static const _degreesAcross = 300.0;

  /// How long a flicked car keeps turning.
  static const _runOn = Duration(milliseconds: 700);

  List<CarSide> get _sides =>
      _settings.carPaint?.sides ?? const [CarSide.right];

  bool get _smooth => _settings.carPaint?.turns ?? false;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_onSettings);
    _turning.addListener(_onSpin);
  }

  void _onSettings() {
    // Turned from somewhere else.
    if (!_held && !_spinning) _angle = _settings.carAngle.toDouble();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    _dropPictures();
    _curve.dispose();
    _turning.dispose();
    super.dispose();
  }

  /// Loads every side, so the car doesn't turn into an empty space.
  void _load() {
    final paint = _settings.carPaint;
    // Two car files both call their paint 'car': the folder tells them apart.
    if (paint == null) return;
    final key = '${paint.car.folder}/${paint.name}';
    if (key == _cached) return;
    _dropPictures();
    _cached = key;
    for (final side in paint.sides) {
      precacheImage(paint.imageFor(side), context);
    }
    if (paint.turns) _pictures = TurnPictures(paint, _angle);
  }

  void _dropPictures() {
    _pictures?.dispose();
    _pictures = null;
  }

  /// Turns smoothly to [angle], which is saved at once.
  void _spin(double angle) {
    _spinFrom = _angle;
    _spinTo = angle;
    _spinning = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _turning.value = 1;
      _onSpin();
    } else {
      _turning
        ..duration = _runOn
        ..forward(from: 0);
    }
    final stop = CarPaint.nearestStep(angle);
    _settings.carAngle = stop;
    _sharpen(stop);
  }

  /// Has the sharp picture ready by the time the car stops at [angle].
  Future<void> _sharpen(int angle) async {
    final image = _settings.carPaint?.turnImage(angle);
    if (image == null) {
      _sharpening = false; // a side: loaded from the start
      return;
    }
    _sharpening = true;
    await precacheImage(image, context);
    // Turned again meanwhile?
    if (mounted && _settings.carAngle == angle) {
      setState(() => _sharpening = false);
    }
  }

  void _onSpin() {
    if (!_spinning) return;
    // Slows down evenly, starting at the speed the finger had.
    final t = Curves.decelerate.transform(_turning.value);
    setState(() {
      _angle = _spinFrom + (_spinTo - _spinFrom) * t;
      if (_turning.value == 1) {
        _spinning = false;
        _angle = CarPaint.nearestStep(_spinTo).toDouble();
      }
    });
  }

  void _onDragStart(DragStartDetails _) {
    _dragged = 0;
    _swiped = false;
    if (!_smooth) return;
    _spinning = false;
    _turning.stop();
    _held = true;
  }

  double get _width => context.size?.width ?? _degreesAcross;

  double _degrees(double pixels) => -pixels * _degreesAcross / _width;

  void _onDragEnd(double speed) {
    if (!_held) return;
    _held = false;
    final onward = _degrees(speed) * _runOn.inMilliseconds / 1000 / 2;
    final end = _angle + onward.clamp(-180, 180);
    _spin((end / CarPaint.turnStep).round() * CarPaint.turnStep.toDouble());
  }

  /// To the next side in this [direction].
  void _arrow(int direction) {
    if (!_smooth) return _turn(direction);
    final from = CarPaint.nearestStep(_settings.carAngle);
    final side = direction > 0
        ? (from ~/ 90 + 1) * 90
        : ((from / 90).ceil() - 1) * 90;
    final way = direction > 0 ? (side - _angle) % 360 : (_angle - side) % 360;
    _spin(_angle + direction * way);
  }

  void _turn(int direction) {
    final sides = _sides;
    final from = _settings.carSide;
    final next = (sides.indexOf(from) + direction) % sides.length;
    _from = from;
    _direction = direction;
    _spinning = false;
    _turning.duration = const Duration(milliseconds: 520);
    if (MediaQuery.disableAnimationsOf(context)) {
      _turning.value = 1;
    } else {
      _turning.forward(from: 0);
    }
    _settings.carAngle = sides[next].angle;
  }

  void _onDrag(DragUpdateDetails d) {
    if (_held) {
      setState(() => _angle += _degrees(d.delta.dx));
      return;
    }
    _dragged += d.delta.dx;
    if (_swiped || _dragged.abs() < _swipe * _width) return;
    _swiped = true;
    _turn(_dragged < 0 ? 1 : -1);
  }

  Widget _picture(CarSide side, int? turn, {(ui.Image, double)? moving}) =>
      CarView(
        color: _settings.carColor,
        night: widget.night,
        side: side,
        turn: turn,
        moving: moving,
      );

  /// One side of the car, swung [away] (0 facing us, ±1 turned away).
  Widget _side(CarSide side, double away) => Opacity(
    key: ValueKey(side),
    opacity: 1 - away.abs(),
    child: FractionalTranslation(
      translation: Offset(0.22 * away, 0),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, -1 / 1100)
          ..rotateY(75 * math.pi / 180 * away),
        child: _picture(side, null),
      ),
    ),
  );

  /// The car at the angle it has turned to.
  Widget _turned() {
    final angle = CarPaint.nearestStep(_angle);
    _pictures?.angle = _angle;
    final moving = _held || _spinning || _sharpening;
    final picture = moving ? _pictures?.nearest : null;
    return _picture(
      CarSide.values.firstWhere(
        (v) => v.angle == angle,
        orElse: () => CarSide.right,
      ),
      angle % 90 == 0 ? null : angle,
      moving: picture == null ? null : (picture, _angle),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_settings, _turning]),
    builder: (context, _) {
      final side = _settings.carSide;
      final label = _smooth
          ? viewLabel(CarPaint.nearestStep(_angle))
          : side.label;
      final from = _from;
      final t = _curve.value;
      final scheme = Theme.of(context).colorScheme;
      final car = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDrag,
        onHorizontalDragEnd: (d) => _onDragEnd(d.primaryVelocity ?? 0),
        onHorizontalDragCancel: () => _onDragEnd(0),
        child: Stack(
          children: [
            if (_smooth)
              _turned()
            else if (_turning.isAnimating &&
                from != null &&
                from != side &&
                _sides.contains(from))
              _side(from, -_direction * t),
            if (!_smooth) _side(side, _direction * (1 - t)),
          ],
        ),
      );
      final back = IconButton.outlined(
        tooltip: 'Turn back',
        iconSize: 32,
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: () => _arrow(-1),
      );
      final forward = IconButton.outlined(
        tooltip: 'Turn forward',
        iconSize: 32,
        icon: const Icon(Icons.chevron_right_rounded),
        onPressed: () => _arrow(1),
      );
      final heading = widget.heading;
      if (heading != null) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: 12),
                back,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(label, style: const TextStyle(fontSize: 16)),
                ),
                forward,
              ],
            ),
            const SizedBox(height: 8),
            AspectRatio(aspectRatio: CarTurner.pictureShape, child: car),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(aspectRatio: CarTurner.pictureShape, child: car),
          const SizedBox(height: 8),
          Row(
            children: [
              back,
              Expanded(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final s in _sides)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: s == side ? accent : scheme.outlineVariant,
                            ),
                          ),
                      ],
                    ),
                    Text(label, style: const TextStyle(fontSize: 17)),
                  ],
                ),
              ),
              forward,
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Swipe to turn the car. The home screen keeps the view you stop on.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      );
    },
  );
}
