import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/drive_tracker.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/setup_status.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'settings_sheet.dart';

const _done = Color(0xFF34C759);

/// First-run setup: default home, location, now-playing access, car + theme.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _status.refresh().then((_) {
      if (mounted) setState(() => _step = _status.firstOpen ?? SetupStep.car);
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
    final after = SetupStep.values
        .skip(_step.index + 1)
        .where((s) => !_status.isDone(s))
        .firstOrNull;
    final open = after ?? _status.firstOpen;
    if (open == null || open == _step) {
      setState(() {}); // stay; the finish button shows
    } else {
      setState(() => _step = open);
    }
  }

  void _close() {
    AppSettings.instance.setupSeen = true;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: _status,
            builder: (context, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 360,
                  child: _StepList(
                    current: _step,
                    onPick: (s) => setState(() => _step = s),
                  ),
                ),
                const SizedBox(width: 32),
                Expanded(child: _content(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final done = _status.isDone(_step);
    final page = _page(_step);
    final last = _status.allDone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Step ${_step.index + 1} of ${SetupStep.values.length}',
              style: t.titleMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _close,
              child: Text(last ? 'Close' : 'Finish later'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          page.title,
          style: t.displaySmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(page.body, style: t.titleMedium?.copyWith(color: muted)),
        const SizedBox(height: 22),
        Expanded(
          child: SingleChildScrollView(
            child: done && _step != SetupStep.car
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
              TextButton(onPressed: _skip, child: const Text('Skip for now')),
          ],
        ),
      ],
    );
  }

  void _skip() {
    final after = SetupStep.values.skip(_step.index + 1).firstOrNull;
    if (after == null) {
      _close();
    } else {
      setState(() => _step = after);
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
      title: 'Pick your car',
      body: 'Choose the car and colour shown on your home screen.',
      detail: const _CarPicker(),
      action: 'Looks good',
      onAction: () {
        AppSettings.instance.setupCarDone = true;
        _recheck().then((_) => _next());
      },
    ),
  };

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
  final VoidCallback onAction;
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
    SetupStep.car: ('Pick your car', 'Model, colour and theme'),
  };

  @override
  Widget build(BuildContext context) {
    final status = SetupStatus.instance;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final total = SetupStep.values.length;
    final doneCount = total - status.remaining;
    return DashCard(
      padding: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.speed_rounded, color: accent, size: 32),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Car Launcher',
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '$doneCount of $total done',
                    style: t.bodyMedium?.copyWith(color: muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 16),
          for (final s in SetupStep.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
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
                    padding: const EdgeInsets.all(12),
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
                                style: t.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _titles[s]!.$2,
                                style: t.bodySmall?.copyWith(color: muted),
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
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: done
          ? const Icon(Icons.check_rounded, color: Colors.white)
          : Text(
              '$number',
              style: TextStyle(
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
      padding: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${i + 1}',
                      style: t.titleMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(child: Text(lines[i], style: t.titleMedium)),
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
    padding: 22,
    child: Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: _done, size: 36),
        const SizedBox(width: 14),
        Text(
          'Done',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _CarPicker extends StatelessWidget {
  const _CarPicker();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CarModelPicker(),
                const SizedBox(height: 12),
                if (s.carPhoto != null) const AquaPaintPicker(),
                const SizedBox(height: 16),
                Text('Theme', style: t.titleMedium),
                const SizedBox(height: 8),
                SegmentedButton<ThemeChoice>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: ThemeChoice.auto, label: Text('Auto')),
                    ButtonSegment(value: ThemeChoice.day, label: Text('Day')),
                    ButtonSegment(
                      value: ThemeChoice.night,
                      label: Text('Night'),
                    ),
                  ],
                  selected: {s.theme},
                  onSelectionChanged: (v) => s.theme = v.first,
                ),
              ],
            ),
          ),
          const SizedBox(width: 24),
          SizedBox(
            width: 340,
            child: CarView(
              color: s.carColor,
              night: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
        ],
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
      textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      shape: const StadiumBorder(),
    ),
    onPressed: onTap,
    child: Text(label),
  );
}
