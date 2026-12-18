import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/reverse_watch.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import 'camera_screen.dart';
import 'head_unit_log_screen.dart';
import 'settings_screen.dart';

/// Settings → Reverse camera.
class CameraSettingsPage extends StatefulWidget {
  const CameraSettingsPage({super.key});

  @override
  State<CameraSettingsPage> createState() => _CameraSettingsPageState();
}

class _CameraSettingsPageState extends State<CameraSettingsPage> {
  List<CameraDescription>? _cams;
  List<AppInfo> _cameraApps = const [];

  @override
  void initState() {
    super.initState();
    ReverseWatch.instance.hold(this); // shows whether the sensors work
    availableCameras()
        .then((c) => c, onError: (Object _) => <CameraDescription>[])
        .then((c) {
          if (mounted) setState(() => _cams = c);
        });
    NativeBridge.apps().then((all) {
      const words = [
        'camera',
        'avin',
        'backcar',
        'reverse',
        'rearview',
        'dvr',
        'cam',
      ];
      final found = all
          .where(
            (a) => words.any(
              (w) =>
                  a.label.toLowerCase().contains(w) ||
                  a.package.toLowerCase().contains(w),
            ),
          )
          .where((a) => !a.package.contains('car_launcher'))
          .toList();
      if (mounted) setState(() => _cameraApps = found);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    ReverseWatch.instance.release(this);
    super.dispose();
  }

  String _camLabel(CameraDescription c) {
    final dir = switch (c.lensDirection) {
      CameraLensDirection.back => 'back',
      CameraLensDirection.front => 'front',
      CameraLensDirection.external => 'plugged in',
    };
    return 'Camera ${c.name} ($dir)';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final w = ReverseWatch.instance;
    final cams = _cams;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      children: [
        SettingsGroup('Camera', [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                padding: const EdgeInsets.all(18),
              ),
              icon: const Icon(Icons.videocam_rounded),
              label: const Text(
                'Open camera now',
                style: TextStyle(fontSize: 17),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const CameraScreen()),
              ),
            ),
          ),
          if (cams == null)
            const Center(child: CircularProgressIndicator())
          else if (cams.isEmpty)
            Text(
              'No camera is shared with apps on this unit. Your unit still shows its own '
              'camera in reverse; pick its camera app below to open it from the launcher.',
              style: TextStyle(fontSize: 17, color: muted),
            )
          else ...[
            SettingsRow(
              title: 'Reversing camera',
              child: SettingsPills<String>(
                values: [for (final c in cams) c.name],
                selected: s.rearCamera ?? _defaultRear(cams),
                label: (n) => _camLabel(cams.firstWhere((c) => c.name == n)),
                onSelect: (n) => s.rearCamera = n,
              ),
            ),
            SettingsRow(
              title: 'Second camera',
              subtitle:
                  'A front or dashcam camera, switched with the button on the camera screen',
              child: SettingsPills<String>(
                values: ['', for (final c in cams) c.name],
                selected: s.frontCamera ?? '',
                label: (n) => n.isEmpty
                    ? 'None'
                    : _camLabel(cams.firstWhere((c) => c.name == n)),
                onSelect: (n) => s.frontCamera = n.isEmpty ? null : n,
              ),
            ),
          ],
          SettingsRow(
            title: 'Unit\'s camera app',
            subtitle: 'Opened when no camera is shared with apps',
            child: _cameraApps.isEmpty
                ? Text(
                    'None found',
                    style: TextStyle(fontSize: 17, color: muted),
                  )
                : SettingsPills<String>(
                    values: ['', for (final a in _cameraApps) a.package],
                    selected: s.cameraApp ?? '',
                    label: (p) => p.isEmpty
                        ? 'None'
                        : _cameraApps.firstWhere((a) => a.package == p).label,
                    onSelect: (p) => s.cameraApp = p.isEmpty ? null : p,
                  ),
          ),
        ]),
        SettingsGroup('When reversing', [
          SettingsSwitch(
            title: 'Open automatically',
            subtitle: w.canDetect
                ? 'Reversing is detected from the unit\'s motion sensors'
                : (w.hasAccel || !w.learnt
                      ? 'Learning which way is forward. Drive normally for a few minutes, '
                            'then reversing is detected from the motion sensors'
                      : 'This unit has no motion sensor, so open the camera from the home screen'),
            value: s.autoCamera,
            onChanged: (v) => s.autoCamera = v,
          ),
          SettingsRow(
            title: 'Keep showing after reversing',
            child: SettingsPills<int>(
              values: const [0, 3, 5, 10],
              selected: s.cameraHoldSec,
              label: (v) => v == 0 ? 'Close at once' : '$v s',
              onSelect: (v) => s.cameraHoldSec = v,
            ),
          ),
          SettingsRow(
            title: 'Music',
            child: SettingsPills<ReverseMusic>(
              values: ReverseMusic.values,
              selected: s.reverseMusic,
              label: (m) => m.label,
              onSelect: (m) => s.reverseMusic = m,
            ),
          ),
          SettingsSwitch(
            title: 'Reversing beeps',
            subtitle:
                'Beeps that get faster the faster you reverse. The car has no parking '
                'sensors, so they don\'t measure distance; they remind you to go slowly',
            value: s.reverseBeeps,
            onChanged: (v) => s.reverseBeeps = v,
          ),
          if (w.learnt)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text(
                  'Relearn which way is forward',
                  style: TextStyle(fontSize: 16),
                ),
                onPressed: w.relearn,
              ),
            ),
        ]),
        SettingsGroup('Picture', [
          SettingsSwitch(
            title: 'Guide lines',
            subtitle: 'Red at 0.5 m, amber at 1 m, green up to 3 m',
            value: s.guideLines,
            onChanged: (v) => s.guideLines = v,
          ),
          SettingsSwitch(
            title: 'Lines bend as you turn',
            subtitle: w.hasGyro || !w.hasAccel
                ? 'Shows where the car will go for the way you\'re steering, and which side you\'re turning'
                : 'Needs a gyroscope, which this unit doesn\'t report',
            value: s.bendingLines,
            onChanged: (v) => s.bendingLines = v,
          ),
          SettingsSwitch(
            title: 'Mirror the picture',
            subtitle: 'Turn on if left and right look swapped',
            value: s.cameraMirror,
            onChanged: (v) => s.cameraMirror = v,
          ),
        ]),
        SettingsGroup('Not working?', [
          SettingsLink(
            Icons.receipt_long_outlined,
            'Head unit log',
            'Test each camera and see why one doesn\'t open',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const HeadUnitLogScreen(),
              ),
            ),
          ),
        ]),
      ],
    );
  }

  String _defaultRear(List<CameraDescription> cams) => cams
      .firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      )
      .name;
}
