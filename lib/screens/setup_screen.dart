import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/drive_tracker.dart';
import '../services/headlights.dart' show Headlights, findLightSignal;
import '../services/native_bridge.dart';
import '../services/sense_bridge.dart';
import '../services/settings.dart';
import '../services/setup_status.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'car_profile_card.dart' show editCarBrand;
import 'set_wheels_page.dart';
import 'settings_screen.dart' show askText;
import 'settings_sheet.dart';

const _done = Color(0xFF3DDC84);
const _skipped = Color(0xFFFFB020);

/// Setup is always dark, whatever the home screen's theme.
const _background = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF12171F), Color(0xFF0D1017)],
);

/// First-run setup: default home, location, now-playing access, headlights,
/// and the car, which is optional.
/// Steps finished in Android settings are picked up when the user comes back.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const SetupScreen()),
  );

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  final _status = SetupStatus.instance;
  SetupStep _step = SetupStep.home;

  /// Head unit values read with the lights off, on, off and on again.
  final _readings = <Map<String, String>>[];
  bool _reading = false;
  bool _noSignal = false;

  /// Teaching again although the headlight step is done.
  bool _again = false;

  /// Goes up when a check is dropped, so a late reading is ignored.
  int _check = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _status.refresh().then((_) {
      if (mounted) setState(() => _step = _status.firstOpen ?? _step);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recheck(advance: true);
  }

  /// Re-reads the step states; moves on if the current step just got done.
  Future<void> _recheck({bool advance = false}) async {
    final wasDone = _status.isDone(_step);
    await _status.refresh();
    if (!mounted) return;
    if (advance && !wasDone && _status.isDone(_step)) _next();
    setState(() {});
  }

  void _next() {
    final after = SetupStep.required
        .where((s) => s.index > _step.index && !_status.isDone(s))
        .firstOrNull;
    final open = after ?? _status.firstOpen;
    if (open == null || open == _step) {
      setState(() {}); // stay; the finish button shows
    } else {
      _go(open);
    }
  }

  void _go(SetupStep step) => setState(() {
    if (step != _step) _resetLights();
    _step = step;
  });

  void _resetLights() {
    _check++;
    _readings.clear();
    _reading = _noSignal = _again = false;
  }

  /// Takes one reading; after the fourth, looks for what followed the lights.
  Future<void> _readLights() async {
    final check = _check;
    setState(() => _reading = true);
    // Some units react to the lights only after a moment.
    await Future<void>.delayed(const Duration(seconds: 2));
    Map<String, String> r;
    try {
      r = await Sense.signals();
    } catch (_) {
      r = {};
    }
    if (!mounted || check != _check) return;
    _readings.add(r);
    if (_readings.length < 4) {
      setState(() => _reading = false);
      return;
    }
    final found = findLightSignal(_readings);
    if (found == null) {
      setState(() {
        _reading = false;
        _noSignal = true;
      });
      return;
    }
    final s = AppSettings.instance;
    s.lightSignal = found;
    s.setupNoLightSignal = false;
    // Day and Night were picked on purpose; leave those alone.
    if (s.theme == ThemeChoice.auto) s.theme = ThemeChoice.followCar;
    _resetLights();
    await _recheck();
  }

  Future<void> _acceptNoSignal() async {
    // A signal learnt earlier stays in use.
    if (AppSettings.instance.lightSignal == null) {
      AppSettings.instance.setupNoLightSignal = true;
    }
    _resetLights();
    await _recheck();
    if (mounted) _next();
  }

  void _close() {
    AppSettings.instance.setupSeen = true;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        fontFamily: base.textTheme.bodyMedium?.fontFamily,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          primary: accent,
          onSurface: Colors.white,
          onSurfaceVariant: const Color(0xFFA3A8B0),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D1017),
      ),
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: _background),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: ListenableBuilder(
                listenable: _status,
                builder: (context, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 290,
                      child: _StepList(current: _step, onPick: _go),
                    ),
                    const SizedBox(width: 32),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 4, 12, 6),
                        child: Builder(builder: _content),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final done = _status.isDone(_step) && !_again;
    final page = _page(_step);
    final last = _status.allDone && !_again;
    final quiet = TextButton.styleFrom(foregroundColor: muted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              _step.optional
                  ? 'Optional'
                  : 'Step ${_step.index + 1} of ${SetupStep.required.length}',
              style: t.labelMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              style: quiet,
              onPressed: _close,
              child: Text(last ? 'Close' : 'Finish later'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          page.title,
          style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(page.body, style: t.bodyMedium?.copyWith(color: muted)),
        const SizedBox(height: 14),
        Expanded(
          child: SingleChildScrollView(
            child: done && _step == SetupStep.headlights
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LightsDone(onAgain: () => setState(() => _again = true)),
                      if (_status.lightsKnown) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Try it: this lights up with your headlights.',
                          style: t.bodyMedium?.copyWith(color: muted),
                        ),
                        const SizedBox(height: 8),
                        const _ExampleCar(),
                      ],
                    ],
                  )
                : done && _step != SetupStep.car
                ? const _DoneBox()
                : page.detail,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (last)
              _BigButton(label: 'Start driving', onTap: _close)
            else if (done)
              _BigButton(label: 'Next', onTap: _next)
            else
              _BigButton(label: page.action, onTap: page.onAction),
            const SizedBox(width: 16),
            if (!done && !last)
              TextButton(
                style: quiet,
                onPressed: _noSignal
                    ? () => setState(_restartLights)
                    : _again
                    ? () => setState(_resetLights)
                    : _skip,
                child: Text(
                  _noSignal
                      ? 'Try again'
                      : _again
                      ? 'Cancel'
                      : _step == SetupStep.headlights
                      ? 'Not in the car'
                      : 'Skip for now',
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _restartLights() {
    final again = _again;
    _resetLights();
    _again = again;
  }

  void _skip() {
    _status.skip(_step);
    final after = SetupStep.required
        .where((s) => s.index > _step.index)
        .firstOrNull;
    if (after == null) {
      _close();
    } else {
      _go(after);
    }
  }

  _Page _page(SetupStep step) => switch (step) {
    SetupStep.home => _Page(
      title: 'Make it your home screen',
      body: 'Car Launcher opens every time you start the car or press Home.',
      detail: const _Instructions([
        'Tap the button below',
        'Open "Home app" and choose Car Launcher',
        'Press Back to return here',
      ]),
      action: 'Open home settings',
      onAction: NativeBridge.openHomeSettings,
    ),
    SetupStep.location => _Page(
      title: 'Turn on location',
      body: 'Speed, trip, heading and local weather all come from GPS.',
      detail: _Instructions([
        if (_status.gpsOff) 'Switch on "Use location" in Android settings',
        if (_status.locationBlocked)
          'Open Permissions → Location and choose "Allow"'
        else
          'Tap the button, then choose "While using the app"',
        'Speed and weather show on the home screen straight away',
      ]),
      action: _status.gpsOff
          ? 'Turn on GPS'
          : _status.locationBlocked
          ? 'Open app settings'
          : 'Allow location',
      onAction: _allowLocation,
    ),
    SetupStep.music => _Page(
      title: 'Show your music',
      body:
          'Allow "Car Launcher – now playing" so the song, cover and '
          'controls appear on the home screen. Nothing else is read.',
      detail: const _Instructions([
        'Tap the button below',
        'Find "Car Launcher – now playing" and switch it on',
        'Press Back to return here',
      ]),
      action: 'Open notification access',
      onAction: NativeBridge.openNotificationAccess,
    ),
    SetupStep.car => _Page(
      title: 'Add your car',
      body:
          'Show your car on the home screen. You can also do this later in '
          'Settings.',
      detail: const _CarPicker(),
      action: 'Looks good',
      onAction: () {
        AppSettings.instance.setupCarDone = true;
        _recheck().then((_) => _next());
      },
    ),
    SetupStep.headlights => _lightsPage(),
  };

  _Page _lightsPage() {
    if (_status.isDone(SetupStep.headlights) && !_again) {
      return _Page(
        title: 'Headlights',
        body: 'Used for the dusk reminder and the "Follow car" theme.',
        detail: const SizedBox(),
        action: 'Next',
        onAction: _next,
      );
    }
    if (_noSignal) {
      return _Page(
        title: 'No signal found',
        body:
            'Nothing your player shares with apps followed the headlights. '
            'The wire may not be connected, or the maker keeps it private.',
        detail: const _Instructions([
          'Auto theme still goes dark after sunset',
          'The dusk reminder still works by the time of sunset',
        ]),
        action: 'Continue without it',
        onAction: _acceptNoSignal,
      );
    }
    final n = _readings.length;
    final on = n.isOdd;
    final state = on ? 'ON' : 'OFF';
    return _Page(
      title: n < 2
          ? 'Switch your headlights $state'
          : 'Once more: headlights $state',
      body: switch (n) {
        0 =>
          'Park first, with the car on or in accessory mode. We will find '
              'the signal your player gets from the headlights.',
        1 => 'Use the low beam, not "auto".',
        _ => 'A second round makes sure it really is the headlights.',
      },
      detail: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LightsProgress(taken: n, reading: _reading),
          const SizedBox(height: 14),
          _ExampleCar(lights: on),
        ],
      ),
      action: on ? 'Lights are on' : 'Lights are off',
      onAction: _reading ? null : _readLights,
    );
  }

  Future<void> _allowLocation() async {
    if (_status.gpsOff) {
      await Geolocator.openLocationSettings();
      return; // picked up on resume
    }
    if (_status.locationBlocked) {
      await Geolocator.openAppSettings();
      return;
    }
    await Geolocator.requestPermission();
    await DriveTracker.instance.start();
    await _recheck(advance: true);
  }
}

class _Page {
  const _Page({
    required this.title,
    required this.body,
    required this.detail,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String body;
  final Widget detail;
  final String action;
  final VoidCallback? onAction;
}

// ---------------------------------------------------------------------------

class _StepList extends StatelessWidget {
  const _StepList({required this.current, required this.onPick});

  final SetupStep current;
  final ValueChanged<SetupStep> onPick;

  static const _titles = {
    SetupStep.home: ('Set as default', 'Opens when the car starts'),
    SetupStep.location: ('Turn on GPS', 'Speed, trip and weather'),
    SetupStep.music: ('Allow now playing', 'Music on your home screen'),
    SetupStep.headlights: ('Set up headlights', 'Goes dark with your lights'),
    SetupStep.car: ('Add your car', 'Optional'),
  };

  @override
  Widget build(BuildContext context) {
    final status = SetupStatus.instance;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final total = SetupStep.required.length;
    final doneCount = total - status.remaining;
    return DashCard(
      padding: 14,
      // Scrolls on short screens.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.speed_rounded, color: accent, size: 24),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Car Launcher',
                      style: t.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$doneCount of $total done',
                      style: t.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: doneCount / total),
                duration: const Duration(milliseconds: 400),
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 5,
                  color: accent,
                  backgroundColor: muted.withValues(alpha: 0.2),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (final s in SetupStep.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Material(
                  color: s == current
                      ? Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.07)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onPick(s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          _StepBadge(
                            number: s.index + 1,
                            done: status.isDone(s),
                            current: s == current,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _titles[s]!.$1,
                                  style: t.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  status.isDone(s)
                                      ? 'Done'
                                      : status.isSkipped(s) && s != current
                                      ? 'Skipped'
                                      : _titles[s]!.$2,
                                  style: t.labelSmall?.copyWith(
                                    color: status.isDone(s)
                                        ? _done
                                        : status.isSkipped(s) && s != current
                                        ? _skipped
                                        : muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

class _StepBadge extends StatelessWidget {
  const _StepBadge({
    required this.number,
    required this.done,
    required this.current,
  });

  final int number;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? _done
        : current
        ? accent
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        gradient: current && !done ? _accentFade() : null,
        shape: BoxShape.circle,
      ),
      child: done
          ? const Icon(Icons.check_rounded, color: Colors.black, size: 18)
          : Text(
              '$number',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: current ? Colors.white : null,
              ),
            ),
    );
  }
}

class _Instructions extends StatelessWidget {
  const _Instructions(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DashCard(
      padding: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${i + 1}',
                      style: t.bodyMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(child: Text(lines[i], style: t.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DoneBox extends StatelessWidget {
  const _DoneBox();

  @override
  Widget build(BuildContext context) => DashCard(
    padding: 16,
    child: Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: _done, size: 26),
        const SizedBox(width: 14),
        Text(
          'Done',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// The four readings as dots, with what happens now beside them.
class _LightsProgress extends StatelessWidget {
  const _LightsProgress({required this.taken, required this.reading});

  final int taken;
  final bool reading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(
              i.isOdd ? Icons.lightbulb_rounded : Icons.lightbulb_outline,
              size: 26,
              color: i < taken
                  ? _done
                  : i == taken
                  ? accent
                  : scheme.onSurface.withValues(alpha: 0.2),
            ),
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            reading ? 'Checking…' : 'Check ${taken + 1} of 4',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// The driver's car with its lamps on or off; null follows the real ones. An
/// own photo, or a built-in car whose lamps aren't measured, has no lamps we
/// could light, so then it's the low beam sign from the dashboard.
class _ExampleCar extends StatelessWidget {
  const _ExampleCar({this.lights});

  final bool? lights;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final paint = s.carImagePath == null ? s.carPaint : null;
    if (paint == null || !paint.car.lamps) {
      return ListenableBuilder(
        listenable: Headlights.instance,
        builder: (_, _) =>
            _LowBeamSign(on: lights ?? Headlights.instance.on ?? false),
      );
    }
    return SizedBox(
      width: 320,
      child: CarView(
        color: s.carColor,
        night: true,
        lights: lights,
        example: paint,
      ),
    );
  }
}

class _LowBeamSign extends StatelessWidget {
  const _LowBeamSign({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
    label: on ? 'Headlights on' : 'Headlights off',
    child: CustomPaint(
      size: const Size(150, 110),
      painter: _LowBeamPainter(on ? _done : const Color(0xFF5A616C)),
    ),
  );
}

class _LowBeamPainter extends CustomPainter {
  _LowBeamPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(82, 12)
        ..quadraticBezierTo(146, 14, 146, 55)
        ..quadraticBezierTo(146, 96, 82, 98)
        ..quadraticBezierTo(98, 55, 82, 12),
      line,
    );
    for (final y in const [18.0, 42.0, 66.0, 90.0]) {
      canvas.drawLine(Offset(64, y), Offset(8, y + 13), line);
    }
  }

  @override
  bool shouldRepaint(_LowBeamPainter old) => old.color != color;
}

/// How the headlight step ended, with a way to run it again.
class _LightsDone extends StatelessWidget {
  const _LightsDone({required this.onAgain});

  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final found = SetupStatus.instance.lightsKnown;
    return DashCard(
      padding: 16,
      child: Row(
        children: [
          Icon(
            found ? Icons.check_circle_rounded : Icons.nights_stay_rounded,
            color: found ? _done : _skipped,
            size: 26,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              !found
                  ? 'No signal from this player. Sunset is used instead.'
                  : s.theme == ThemeChoice.followCar
                  ? 'Found it. The screen goes dark with your headlights.'
                  : 'Found it. Pick the "Follow car" theme to go dark with '
                        'your headlights.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          TextButton(onPressed: onAgain, child: const Text('Check again')),
        ],
      ),
    );
  }
}

class _CarPicker extends StatelessWidget {
  const _CarPicker();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (s.carImagePath == null) ...[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.add_photo_alternate_rounded),
                          label: const Text('Use my own photo'),
                          onPressed: () => chooseCarPhoto(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Works for any car. A side view with the background '
                          'removed looks best.',
                          style: t.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.view_in_ar_rounded),
                          label: const Text('Open car file'),
                          onPressed: () => openCarFile(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'If your seller sent you a 3D car of your own '
                          '(a .car file).',
                          style: t.bodySmall,
                        ),
                        if (s.carPaint != null) ...[
                          const SizedBox(height: 12),
                          const CarModelPicker(),
                          const SizedBox(height: 12),
                          const CarPaintPicker(),
                        ],
                      ] else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(
                                Icons.add_photo_alternate_rounded,
                              ),
                              label: const Text('Change photo'),
                              onPressed: () => chooseCarPhoto(context),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.tire_repair_rounded),
                              label: Text(
                                s.carWheels == null
                                    ? 'Set wheels'
                                    : 'Adjust wheels',
                              ),
                              onPressed: () => SetWheelsPage.open(context),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.delete_outline_rounded),
                              label: const Text('Remove photo'),
                              onPressed: () => removeCarPhoto(context),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  // Smaller on a narrow screen, so the choices keep their room.
                  width: math.min(280, box.maxWidth * 0.42),
                  child: CarView(
                    color: s.carColor,
                    night: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ],
            ),
            // With their own car on screen, its name and theirs for the
            // welcome screen and greetings.
            if (s.hasCarPicture) ...[
              const SizedBox(height: 16),
              Text('About you and your car', style: t.titleSmall),
              const SizedBox(height: 8),
              const _CarDetails(),
            ],
            const SizedBox(height: 16),
            Text('Theme', style: t.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ThemeChoice>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeChoice.auto, label: Text('Auto')),
                ButtonSegment(
                  value: ThemeChoice.followCar,
                  label: Text('Follow car'),
                ),
                ButtonSegment(value: ThemeChoice.day, label: Text('Day')),
                ButtonSegment(value: ThemeChoice.night, label: Text('Night')),
              ],
              selected: {s.theme},
              onSelectionChanged: (v) => s.theme = v.first,
            ),
          ],
        ),
      ),
    );
  }
}

/// Brand, model and the driver's name, each a button that says what is set.
class _CarDetails extends StatelessWidget {
  const _CarDetails();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    Widget button(
      IconData icon,
      String what,
      String value,
      VoidCallback onTap,
    ) => OutlinedButton.icon(
      icon: Icon(value.isEmpty ? Icons.add_rounded : icon),
      label: Text(value.isEmpty ? 'Add $what' : value),
      onPressed: onTap,
    );
    // Const where it is used, so it listens itself.
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          button(
            Icons.sell_outlined,
            'brand',
            s.carBrand,
            () => editCarBrand(context),
          ),
          button(
            Icons.directions_car_rounded,
            'model',
            s.carModelName,
            () async {
              final v = await askText(
                context,
                'Model',
                s.carModelName,
                'e.g. Aqua, Vitz, Fit, Wagon R',
              );
              if (v != null) s.carModelName = v;
            },
          ),
          button(Icons.person_rounded, 'your name', s.userName, () async {
            final v = await askText(
              context,
              'Your name',
              s.userName,
              'Used in "Good morning, …" and on the welcome screen',
            );
            if (v != null) s.userName = v;
          }),
        ],
      ),
    );
  }
}

LinearGradient _accentFade() =>
    LinearGradient(colors: [accent, Color.lerp(accent, Colors.black, 0.38)!]);

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap});

  final String label;

  /// Null while it can't be pressed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        gradient: _accentFade(),
      ),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
          shape: const StadiumBorder(),
        ),
        onPressed: onTap,
        child: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );
}
