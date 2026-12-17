import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/app_nav.dart';
import '../services/drive_tracker.dart';
import '../services/more_bridge.dart';
import '../services/native_bridge.dart';
import '../services/reverse_watch.dart';
import '../services/settings.dart';
import 'settings_screen.dart';

/// Opens the camera automatically while reversing (when switched on).
class ReverseCamera {
  ReverseCamera._();

  static bool _open = false;
  static bool get isOpen => _open;

  static void start() {
    AppSettings.instance.addListener(_sync);
    _sync();
    ReverseWatch.instance.addListener(() {
      final w = ReverseWatch.instance;
      if (w.reversing && !_open && AppSettings.instance.autoCamera) {
        final nav = appNavigator.currentState;
        if (nav != null) {
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => const CameraScreen(auto: true),
            ),
          );
        }
      }
    });
  }

  /// The motion sensors only need to run for the automatic camera.
  static void _sync() => AppSettings.instance.autoCamera
      ? ReverseWatch.instance.hold(ReverseCamera)
      : ReverseWatch.instance.release(ReverseCamera);
}

/// Full-screen reverse camera with guide lines that bend as you turn.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, this.auto = false, this.previewForTest});

  /// Opened by reversing: closes itself a few seconds after reversing ends.
  final bool auto;

  /// Stands in for the camera picture in tests.
  final Widget? previewForTest;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  List<CameraDescription> _cams = const [];
  CameraController? _ctl;
  bool _front = false;
  String? _error;
  bool _loading = true;
  Timer? _beep, _closeTimer;
  int? _closingIn;

  AppSettings get s => AppSettings.instance;
  ReverseWatch get w => ReverseWatch.instance;

  @override
  void initState() {
    super.initState();
    ReverseCamera._open = true;
    final m = s.reverseMusic;
    if (m != ReverseMusic.keep) {
      More.holdAudio(m == ReverseMusic.pause ? 'pause' : 'duck');
    }
    w.hold(this);
    w.addListener(_onWatch);
    DriveTracker.instance.addListener(_onWatch);
    if (widget.previewForTest == null) {
      _init();
    } else {
      _loading = false;
    }
  }

  Future<void> _init() async {
    try {
      _cams = await availableCameras();
    } catch (e) {
      _cams = const [];
    }
    if (_cams.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    await _openCamera();
  }

  CameraDescription? _pick({required bool front}) {
    if (_cams.isEmpty) return null;
    final name = front ? s.frontCamera : s.rearCamera;
    for (final c in _cams) {
      if (c.name == name) return c;
    }
    if (front) return null;
    return _cams.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => _cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.external,
        orElse: () => _cams.first,
      ),
    );
  }

  Future<void> _openCamera() async {
    final cam = _pick(front: _front) ?? _pick(front: false);
    if (cam == null) return;
    final old = _ctl;
    setState(() {
      _ctl = null;
      _loading = true;
      _error = null;
    });
    await old?.dispose();
    final ctl = CameraController(
      cam,
      ResolutionPreset.high,
      enableAudio: false,
    );
    try {
      await ctl.initialize();
      if (!mounted) {
        await ctl.dispose();
        return;
      }
      setState(() {
        _ctl = ctl;
        _loading = false;
      });
    } on CameraException catch (e) {
      await ctl.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              e.code == 'CameraAccessDenied' ||
                  e.code == 'CameraAccessDeniedWithoutPrompt'
              ? 'Camera permission was refused. Allow it in Android settings → Apps → Car Launcher.'
              : 'The camera could not be opened (${e.description ?? e.code}).';
        });
      }
    }
  }

  void _onWatch() {
    if (!mounted) return;
    // Beeps while reversing, faster when moving faster.
    final interval = s.reverseBeeps && w.reversing
        ? beepInterval(DriveTracker.instance.speedKmh)
        : null;
    if (interval == null) {
      _beep?.cancel();
      _beep = null;
    } else if (_beep == null || _beepEvery != interval) {
      _beep?.cancel();
      _beepEvery = interval;
      NativeBridge.tick().catchError((Object _) {});
      _beep = Timer.periodic(
        interval,
        (_) => NativeBridge.tick().catchError((Object _) {}),
      );
    }
    // Auto mode: close a few seconds after reversing ends.
    if (widget.auto) {
      if (w.reversing) {
        _closeTimer?.cancel();
        _closeTimer = null;
        _closingIn = null;
      } else if (_closeTimer == null) {
        _closingIn = s.cameraHoldSec;
        _closeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
          final left = (_closingIn ?? 0) - 1;
          if (left <= 0) {
            t.cancel();
            if (mounted) Navigator.maybePop(context);
          } else if (mounted) {
            setState(() => _closingIn = left);
          }
        });
      }
    }
    setState(() {});
  }

  Duration? _beepEvery;

  @override
  void dispose() {
    ReverseCamera._open = false;
    w.removeListener(_onWatch);
    w.release(this);
    DriveTracker.instance.removeListener(_onWatch);
    _beep?.cancel();
    _closeTimer?.cancel();
    _ctl?.dispose();
    More.releaseAudio();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasSecond =
        widget.previewForTest == null && _pick(front: true) != null;
    final mirror = s.cameraMirror;
    final k = s.bendingLines ? w.curvature : 0.0;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Transform.flip(flipX: mirror, child: _picture()),
          if (s.guideLines &&
              !_front &&
              (_ctl != null || widget.previewForTest != null))
            CustomPaint(
              painter: GuideLinesPainter(curvature: k, mirrored: mirror),
            ),
          // Top bar
          Positioned(
            left: 24,
            top: 20,
            right: 24,
            child: Row(
              children: [
                _RoundButton(
                  icon: Icons.close_rounded,
                  label: 'Close',
                  onTap: () => Navigator.maybePop(context),
                ),
                const SizedBox(width: 16),
                _Chip(
                  icon: _front
                      ? Icons.videocam_rounded
                      : Icons.u_turn_left_rounded,
                  text: _front
                      ? 'Front camera'
                      : (w.reversing ? 'Reversing' : 'Rear camera'),
                  color: w.reversing ? const Color(0xFFFF6D00) : Colors.white24,
                ),
                if (_closingIn != null) ...[
                  const SizedBox(width: 12),
                  _Chip(
                    icon: Icons.timer_outlined,
                    text: 'Closing in $_closingIn s',
                    color: Colors.white24,
                  ),
                ],
                const Spacer(),
                if (hasSecond) ...[
                  _RoundButton(
                    icon: Icons.cameraswitch_rounded,
                    label: _front ? 'Rear camera' : 'Front camera',
                    onTap: () {
                      _front = !_front;
                      _openCamera();
                    },
                  ),
                  const SizedBox(width: 12),
                ],
                _RoundButton(
                  icon: Icons.flip_rounded,
                  label: 'Mirror',
                  selected: mirror,
                  onTap: () => s.cameraMirror = !mirror,
                ),
                const SizedBox(width: 12),
                _RoundButton(
                  icon: Icons.straighten_rounded,
                  label: 'Guide lines',
                  selected: s.guideLines,
                  onTap: () => s.guideLines = !s.guideLines,
                ),
              ],
            ),
          ),
          // Which way the car is turning.
          if (!_front && s.bendingLines && s.guideLines)
            Positioned(
              bottom: 28,
              left: 32,
              child: _TurnLabel(side: turnSide(k)),
            ),
        ],
      ),
    );
  }

  Widget _picture() {
    final test = widget.previewForTest;
    if (test != null) return test;
    final ctl = _ctl;
    if (ctl != null && ctl.value.isInitialized) {
      final size = ctl.value.previewSize;
      // Fill the screen; previewSize is landscape (width > height).
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: size == null ? 1280 : math.max(size.width, size.height),
            height: size == null ? 720 : math.min(size.width, size.height),
            child: CameraPreview(ctl),
          ),
        ),
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    return _NoCamera(error: _error);
  }
}

/// Shown when no camera is visible to apps.
class _NoCamera extends StatelessWidget {
  const _NoCamera({this.error});

  final String? error;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final app = s.cameraApp;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              size: 80,
              color: Colors.white54,
            ),
            const SizedBox(height: 18),
            Text(
              error == null ? 'No camera found' : 'Camera not available',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              error ??
                  'This head unit doesn\'t share its reversing camera with apps. '
                      'Your unit still shows its own camera when you shift into reverse. '
                      'You can open the unit\'s camera app from here instead.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 19),
            ),
            const SizedBox(height: 26),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              alignment: WrapAlignment.center,
              children: [
                if (app != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.all(18),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text(
                      'Open camera app',
                      style: TextStyle(fontSize: 18),
                    ),
                    onPressed: () => NativeBridge.launch(app),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.all(18),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.settings_rounded),
                  label: const Text(
                    'Camera settings',
                    style: TextStyle(fontSize: 18),
                  ),
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const SettingsScreen(section: SettingsSection.camera),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TurnLabel extends StatelessWidget {
  const _TurnLabel({required this.side});

  final int side;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (side) {
      1 => (Icons.turn_left_rounded, 'Turning left'),
      -1 => (Icons.turn_right_rounded, 'Turning right'),
      _ => (Icons.straight_rounded, 'Straight'),
    };
    return _Chip(icon: icon, text: text, color: Colors.black54, big: true);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.text,
    required this.color,
    this.big = false,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool big;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: big ? 26 : 18,
      vertical: big ? 14 : 10,
    ),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(40),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: big ? 34 : 24),
        const SizedBox(width: 10),
        Text(
          text,
          style: TextStyle(
            color: Colors.white,
            fontSize: big ? 24 : 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: label,
    style: IconButton.styleFrom(
      fixedSize: const Size(64, 64),
      backgroundColor: selected ? const Color(0xFFFF6D00) : Colors.black54,
      foregroundColor: Colors.white,
    ),
    iconSize: 30,
    icon: Icon(icon),
    onPressed: onTap,
  );
}

/// Parking guide lines: red (0.5 m), amber (1 m) and green (2-3 m) marks,
/// bent along the path the car will take for the current steering.
///
/// The picture is assumed to be a mirror view (like the rear-view mirror),
/// which is how reversing cameras send it; [mirrored] flips everything when
/// the driver turns on Mirror.
class GuideLinesPainter extends CustomPainter {
  GuideLinesPainter({required this.curvature, required this.mirrored});

  /// 1/m, positive = wheels turned left.
  final double curvature;
  final bool mirrored;

  static const _halfWidth = 0.85; // m, half the car's width
  static const _maxS = 3.0; // m behind the bumper

  Offset _project(Size size, double s, double lateralLeft) {
    // Pinhole camera over the bumper: height 0.9 m, looking along the
    // ground, horizon at 30% of the screen.
    const height = 0.9, back = 0.5;
    final f = size.height * 0.68 * back / height;
    final d = s + back;
    final y = size.height * 0.3 + f * height / d;
    final sign = mirrored ? 1 : -1; // mirror view: car's left on the left
    return Offset(size.width / 2 + sign * lateralLeft * f / d, y);
  }

  double _centre(double s) => curvature * s * s / 2;

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      (0.0, 0.5, Color(0xFFFF3B30)),
      (0.5, 1.0, Color(0xFFFFC400)),
      (1.0, _maxS, Color(0xFF34C759)),
    ];
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Straight reference lines, faint, when the path bends.
    if (curvature.abs() > 0.01) {
      final faint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: 0.28);
      for (final side in [-1.0, 1.0]) {
        canvas.drawLine(
          _project(size, 0, side * _halfWidth),
          _project(size, _maxS, side * _halfWidth),
          faint,
        );
      }
    }

    for (final (from, to, color) in colors) {
      line
        ..color = color
        ..strokeWidth = 7;
      for (final side in [-1.0, 1.0]) {
        final path = Path();
        const steps = 24;
        for (var i = 0; i <= steps; i++) {
          final s = from + (to - from) * i / steps;
          final p = _project(size, s, _centre(s) + side * _halfWidth);
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          path,
          line
            ..color = Colors.black.withValues(alpha: 0.45)
            ..strokeWidth = 11,
        );
        canvas.drawPath(
          path,
          line
            ..color = color
            ..strokeWidth = 7,
        );
      }
      // Cross mark at the near end of each band (and the far end of the last).
      for (final s in [from, if (to == _maxS) to]) {
        if (s == 0) continue;
        final a = _project(size, s, _centre(s) + _halfWidth);
        final b = _project(size, s, _centre(s) - _halfWidth);
        final mid = Offset.lerp(a, b, 0.5)!;
        final ticks = Paint()
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = color;
        canvas.drawLine(a, Offset.lerp(a, mid, 0.35)!, ticks);
        canvas.drawLine(b, Offset.lerp(b, mid, 0.35)!, ticks);
      }
    }
  }

  @override
  bool shouldRepaint(GuideLinesPainter old) =>
      old.curvature != curvature || old.mirrored != mirrored;
}
