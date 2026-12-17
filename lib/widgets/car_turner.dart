import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/settings.dart';
import 'car_view.dart';
import 'dash_card.dart';

/// The built-in car in Settings: swipe it, or use the arrows, to turn it. The
/// side it stops on is saved and shown on the home screen.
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
  static const _swipe = 70.0; // logical pixels that count as a swipe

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

  List<CarSide> get _sides =>
      aquaPaint(_settings.carPhoto)?.sides ?? const [CarSide.right];

  @override
  void initState() {
    super.initState();
    _settings.addListener(_load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void dispose() {
    _settings.removeListener(_load);
    _curve.dispose();
    _turning.dispose();
    super.dispose();
  }

  /// Loads every side, so the car doesn't turn into an empty space.
  void _load() {
    final paint = aquaPaint(_settings.carPhoto);
    if (paint == null || paint.name == _cached) return;
    _cached = paint.name;
    for (final side in paint.sides) {
      precacheImage(paint.imageFor(side), context);
    }
  }

  void _turn(int direction) {
    final sides = _sides;
    final from = _settings.carSide;
    final next = (sides.indexOf(from) + direction) % sides.length;
    _from = from;
    _direction = direction;
    if (MediaQuery.disableAnimationsOf(context)) {
      _turning.value = 1;
    } else {
      _turning.forward(from: 0);
    }
    _settings.carAngle = sides[next].angle;
  }

  void _onDrag(DragUpdateDetails d) {
    _dragged += d.delta.dx;
    if (_swiped || _dragged.abs() < _swipe) return;
    _swiped = true;
    _turn(_dragged < 0 ? 1 : -1);
  }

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
        child: CarView(
          color: _settings.carColor,
          night: widget.night,
          side: side,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_settings, _turning]),
    builder: (context, _) {
      final side = _settings.carSide;
      final from = _from;
      final t = _curve.value;
      final scheme = Theme.of(context).colorScheme;
      final car = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _dragged = 0;
          _swiped = false;
        },
        onHorizontalDragUpdate: _onDrag,
        child: Stack(
          children: [
            if (_turning.isAnimating &&
                from != null &&
                from != side &&
                _sides.contains(from))
              _side(from, -_direction * t),
            _side(side, _direction * (1 - t)),
          ],
        ),
      );
      final back = IconButton.outlined(
        tooltip: 'Turn back',
        iconSize: 32,
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: () => _turn(-1),
      );
      final forward = IconButton.outlined(
        tooltip: 'Turn forward',
        iconSize: 32,
        icon: const Icon(Icons.chevron_right_rounded),
        onPressed: () => _turn(1),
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
                  child: Text(side.label, style: const TextStyle(fontSize: 16)),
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
          car,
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
                    Text(side.label, style: const TextStyle(fontSize: 17)),
                  ],
                ),
              ),
              forward,
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Swipe to turn the car. The home screen keeps the side you stop on.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      );
    },
  );
}
