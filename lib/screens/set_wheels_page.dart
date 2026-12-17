import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/car_wheels.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import '../widgets/photo_wheels.dart';

/// The driver fits a circle on each wheel of their own car photo, so the
/// wheels can turn while driving.
class SetWheelsPage extends StatefulWidget {
  const SetWheelsPage({super.key, required this.image});

  final ImageProvider image;

  static Future<void> open(BuildContext context) async {
    final path = AppSettings.instance.carImagePath;
    if (path == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SetWheelsPage(image: FileImage(File(path))),
      ),
    );
  }

  @override
  State<SetWheelsPage> createState() => _SetWheelsPageState();
}

class _SetWheelsPageState extends State<SetWheelsPage>
    with SingleTickerProviderStateMixin {
  final _settings = AppSettings.instance;
  late final AnimationController _spin;

  late final _wheels = (_settings.carWheels ?? CarWheels.guess).both;
  late bool _flip = _settings.carImageFlip;
  int _chosen = 0;

  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (info, _) {
      final aspect = info.image.width / info.image.height;
      info.dispose();
      if (mounted) setState(() => _aspect = aspect);
    },
    onError: (_, _) {
      if (mounted) setState(() => _failed = true);
    },
  );
  double? _aspect; // of the photo, once it has loaded
  bool _failed = false;

  // The wheel as it was when the finger went down
  late PhotoWheel _from;
  Offset _touch = Offset.zero;
  bool _resizing = false;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    _stream = widget.image.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _spin.dispose();
    super.dispose();
  }

  void _change({double dx = 0, double dy = 0, double grow = 0}) => setState(
    () =>
        _wheels[_chosen] = _wheels[_chosen].changed(dx: dx, dy: dy, grow: grow),
  );

  void _save() {
    final [a, b] = _wheels;
    _settings.carImageFlip = _flip;
    _settings.carWheels = a.x <= b.x ? CarWheels(a, b) : CarWheels(b, a);
    Navigator.pop(context);
  }

  void _remove() {
    _settings.carWheels = null;
    Navigator.pop(context);
  }

  // ---- Touch: drag a circle to move it, its handle to resize it ----

  void _down(Offset at, Size size) {
    double far(int i) => (_wheels[i].centerIn(size) - at).distance;
    _resizing = (_handleOf(_wheels[_chosen], size) - at).distance < 26;
    setState(() {
      if (!_resizing) _chosen = far(0) <= far(1) ? 0 : 1;
      _from = _wheels[_chosen];
      _touch = at;
    });
  }

  void _drag(Offset at, Size size) => setState(() {
    final c = _from.centerIn(size);
    _wheels[_chosen] = _resizing
        ? _from.changed(
            grow: ((at - c).distance - (_touch - c).distance) / size.width,
          )
        : _from.changed(
            dx: (at.dx - _touch.dx) / size.width,
            dy: (at.dy - _touch.dy) / size.height,
          );
  });

  Widget _editor(double aspect) => Center(
    child: AspectRatio(
      aspectRatio: aspect,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return Transform.flip(
            flipX: _flip,
            child: GestureDetector(
              key: const ValueKey('wheels'),
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => _down(d.localPosition, size),
              onPanUpdate: (d) => _drag(d.localPosition, size),
              child: CustomPaint(
                foregroundPainter: _CirclePainter(
                  List.of(_wheels),
                  _chosen,
                  accent,
                ),
                child: Image(
                  image: widget.image,
                  width: size.width,
                  height: size.height,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// The chosen wheel up close and turning: off-centre circles show at once.
  Widget _closeUp(double aspect) {
    const side = 170.0;
    final w = _wheels[_chosen];
    const rim = side / 2 / 1.3;
    final width = rim / w.radius;
    final size = Size(width, width / aspect);
    PhotoDisc disc(double r, double angle) => PhotoDisc(
      image: widget.image,
      size: size,
      center: w.centerIn(size),
      radius: r,
      angle: angle,
    );
    return Transform.flip(
      flipX: _flip,
      child: SizedBox.square(
        dimension: side,
        child: Stack(
          alignment: Alignment.center,
          children: [
            disc(side / 2, 0),
            AnimatedBuilder(
              animation: _spin,
              builder: (_, _) =>
                  disc(rim, _spin.value * 2 * math.pi * (_flip ? -1 : 1)),
            ),
            IgnorePointer(
              child: Container(
                width: rim * 2,
                height: rim * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: accent.withValues(alpha: 0.7)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nudge(IconData icon, String tip, VoidCallback onTap) =>
      IconButton.filledTonal(
        tooltip: tip,
        iconSize: 26,
        constraints: const BoxConstraints.tightFor(width: 52, height: 48),
        icon: Icon(icon),
        onPressed: onTap,
      );

  Widget _panel(double aspect) {
    const step = 0.001;
    final side = _flip ? -step : step;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _closeUp(aspect),
        const SizedBox(height: 8),
        const Text(
          'The wheel should turn without wobbling',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _nudge(Icons.arrow_back_rounded, 'Left', () => _change(dx: -side)),
            _nudge(
              Icons.arrow_upward_rounded,
              'Up',
              () => _change(dy: -step * aspect),
            ),
            _nudge(
              Icons.arrow_downward_rounded,
              'Down',
              () => _change(dy: step * aspect),
            ),
            _nudge(
              Icons.arrow_forward_rounded,
              'Right',
              () => _change(dx: side),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _nudge(Icons.remove_rounded, 'Smaller', () => _change(grow: -step)),
            const Expanded(child: Text('Size', textAlign: TextAlign.center)),
            _nudge(Icons.add_rounded, 'Bigger', () => _change(grow: step)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final aspect = _aspect;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set wheels'),
        actions: [
          if (aspect != null) ...[
            TextButton.icon(
              icon: const Icon(Icons.flip_rounded),
              label: const Text('Flip'),
              onPressed: () => setState(() => _flip = !_flip),
            ),
            if (_settings.carWheels != null)
              TextButton(
                onPressed: _remove,
                child: const Text('Don\'t turn the wheels'),
              ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 28),
              ),
              onPressed: _save,
              child: const Text('Save', style: TextStyle(fontSize: 17)),
            ),
          ],
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: _failed
            ? const Center(child: Text('This photo can\'t be opened.'))
            : aspect == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          const Text(
                            'Drag each circle onto a wheel and fit it to the '
                            'metal rim, inside the tyre. Drag the dot to '
                            'resize. The car should face right: if not, tap '
                            'Flip. Works best with a straight side view.',
                          ),
                          const SizedBox(height: 12),
                          Expanded(child: _editor(aspect)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 232,
                      child: Center(
                        child: SingleChildScrollView(child: _panel(aspect)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// The dot that resizes a circle, a little outside it so a finger on it
/// doesn't hide the rim.
Offset _handleOf(PhotoWheel w, Size size) =>
    w.centerIn(size) +
    Offset.fromDirection(-math.pi / 4, w.radiusIn(size) + 24);

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.wheels, this.chosen, this.color);

  final List<PhotoWheel> wheels;
  final int chosen;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, w) in wheels.indexed) {
      final c = w.centerIn(size), r = w.radiusIn(size);
      final on = i == chosen;
      final ink = on ? color : Colors.white;
      // A dark edge keeps the line visible on any photo.
      for (final (shade, width) in [(Colors.black54, 4.0), (ink, 2.0)]) {
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = shade;
        canvas.drawCircle(c, r, line);
        canvas.drawLine(c - const Offset(6, 0), c + const Offset(6, 0), line);
        canvas.drawLine(c - const Offset(0, 6), c + const Offset(0, 6), line);
        if (on) {
          canvas.drawLine(
            c + Offset.fromDirection(-math.pi / 4, r),
            _handleOf(w, size),
            line,
          );
        }
      }
      if (on) {
        final dot = _handleOf(w, size);
        canvas.drawCircle(dot, 11, Paint()..color = Colors.black54);
        canvas.drawCircle(dot, 9, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_CirclePainter old) => true;
}
